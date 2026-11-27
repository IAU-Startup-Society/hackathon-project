/**
 * Gemini keyframe-analysis adapter (P02-T03; 07 §5.5–§5.7, 03 §4).
 *
 * One upright JPEG + versioned instructions go to `models/{model}:generateContent` with a
 * provider-facing JSON schema; the reply is mapped to the canonical `keyframe-analysis` v1.0
 * shape here (box reorder/scale, attribute filtering), and the service applies the post-rules
 * (box sanity, minimum area). Every bound is enforced by our validation, never assumed from
 * the provider's structured-output mode.
 *
 * The API key travels only in the `x-goog-api-key` header: never in the URL, an error message
 * or a log line. This module logs nothing.
 */
import { setTimeout as sleep } from 'node:timers/promises';
import {
  AI_FEATURE_TYPES,
  type AiFeatureType,
  ANALYSIS_SCHEMA_VERSION,
  BLOCKS_PASSAGE,
  DOOR_OPERATIONS,
  FEATURE_VISIBILITIES,
  type FeatureAttributes,
  HANDRAIL_PRESENCE,
  HANDRAIL_SIDES,
  KeyframeAnalysisV1,
  LIMITATIONS,
  OBSTRUCTION_KINDS,
  type ReadinessCheckStatus,
  SCENE_QUALITIES,
  SCENE_TYPES,
  SURFACE_CONDITIONS,
} from '@accesslens/contracts';
import { buildUserTurn, loadPrompt } from './prompt.js';
import {
  InvalidProviderOutputError,
  type KeyframeAnalysisProvider,
  type KeyframeInput,
  type ProviderResult,
  ProviderUnavailableError,
} from './provider.js';

// ── Pricing (03 §4.1, USD per 1 M tokens; thinking tokens are billed as output) ──────────────

export interface GeminiPricing {
  inPerM: number;
  outPerM: number;
}

export const GEMINI_PRICING: Readonly<Record<string, GeminiPricing>> = {
  'gemini-4-hydrogen': { inPerM: 1.5, outPerM: 7.5 },
  'gemini-3.5-flash-lite': { inPerM: 0.3, outPerM: 2.5 },
};

/** Price for a model id (exact or `<id>-<suffix>`); unknown models are priced as Hydrogen (the upper bound). */
export function defaultGeminiPricing(model: string): GeminiPricing {
  const key = Object.keys(GEMINI_PRICING).find((k) => model === k || model.startsWith(`${k}-`));
  return GEMINI_PRICING[key ?? 'gemini-4-hydrogen']!;
}

/** tokens × $/M = micro-USD. */
export function estimateCostMicroUsd(usage: ProviderResult['usage'], pricing: GeminiPricing): number {
  return Math.round((usage.inputTokens ?? 0) * pricing.inPerM + (usage.outputTokens ?? 0) * pricing.outPerM);
}

// ── Provider-facing schema and request shape ────────────────────────────────────────────────

type AttributeKey = keyof FeatureAttributes;

/** Attributes the AI may set per feature type (07 §5.2). Human-only attributes appear nowhere. */
export const APPLICABLE_ATTRIBUTES: Readonly<Record<AiFeatureType, readonly AttributeKey[]>> = {
  entrance: [],
  stairs: ['visibleStepCount', 'allStepsVisible', 'handrailLeft', 'handrailRight'],
  step: ['visibleStepCount'],
  threshold: [],
  ramp: ['handrailLeft', 'handrailRight'],
  curb_ramp: [],
  raised_curb: [],
  door: ['doorOperation'],
  handrail: ['sides'],
  elevator: [],
  platform_lift: [],
  escalator: [],
  passage_narrowing: [],
  surface: ['condition'],
  obstruction: ['kind', 'blocksPassage'],
  seating: [],
  accessible_restroom: [],
  accessible_parking: [],
};

const MAX_OBSERVATIONS = 20;
const MAX_LIMITATIONS = 6;
const MIN_STEP_COUNT = 1;
const MAX_STEP_COUNT = 60;

const nullable = (schema: Record<string, unknown>) => ({ anyOf: [schema, { type: 'null' }] });
const stringEnum = (values: readonly string[]) => ({ type: 'string', enum: [...values] });

const ATTRIBUTE_SCHEMAS: Readonly<Record<AttributeKey, Record<string, unknown>>> = {
  visibleStepCount: nullable({ type: 'integer' }),
  allStepsVisible: nullable({ type: 'boolean' }),
  handrailLeft: nullable(stringEnum(HANDRAIL_PRESENCE)),
  handrailRight: nullable(stringEnum(HANDRAIL_PRESENCE)),
  sides: nullable(stringEnum(HANDRAIL_SIDES)),
  doorOperation: nullable(stringEnum(DOOR_OPERATIONS)),
  condition: nullable(stringEnum(SURFACE_CONDITIONS)),
  kind: nullable(stringEnum(OBSTRUCTION_KINDS)),
  blocksPassage: nullable(stringEnum(BLOCKS_PASSAGE)),
};

/**
 * Provider-facing response schema (sent as `responseJsonSchema`). Written within Gemini's
 * documented subset — object, array, string enums, integer, boolean, nullable via `anyOf` with
 * `null` — and deliberately without min/max/maxItems: Gemini may strip such keywords silently
 * (03 §4.1), so our own validation enforces every bound.
 */
export function geminiResponseSchema(): Record<string, unknown> {
  return {
    type: 'object',
    properties: {
      sceneType: stringEnum(SCENE_TYPES),
      sceneQuality: stringEnum(SCENE_QUALITIES),
      sceneTextLooksLikeInstructions: { type: 'boolean' },
      observations: {
        type: 'array',
        items: {
          type: 'object',
          properties: {
            featureType: stringEnum(AI_FEATURE_TYPES),
            visibility: stringEnum(FEATURE_VISIBILITIES),
            // [ymin, xmin, ymax, xmax] on 0–1000 — Gemini's trained detection format.
            box_2d: nullable({ type: 'array', items: { type: 'integer' } }),
            attributes: { type: 'object', properties: { ...ATTRIBUTE_SCHEMAS } },
            limitations: { type: 'array', items: stringEnum(LIMITATIONS) },
          },
          required: ['featureType', 'visibility', 'box_2d', 'attributes', 'limitations'],
        },
      },
    },
    required: ['sceneType', 'sceneQuality', 'sceneTextLooksLikeInstructions', 'observations'],
  };
}

/**
 * The single place that shapes `generationConfig`.
 *
 * NOT YET VERIFIED AGAINST THE LIVE API: field names and values are taken from the Gemini REST
 * documentation (03 §4) because no API key exists yet. Check on the first live call:
 * - `responseJsonSchema` (vs the older OpenAPI-style `responseSchema`) and the `anyOf`+`null` form;
 * - `thinkingConfig.thinkingLevel: 'low'` for both candidate models (Hydrogen defaults to high);
 * - `temperature: 0` — Google advises keeping the default 1.0 on some recent models (looping or
 *   degraded output below 1.0); measure before keeping it;
 * - optionally `mediaResolution: 'MEDIA_RESOLUTION_HIGH'` (03 §4.4 recommends high image
 *   resolution; left out until the default image token count is measured).
 */
export function buildGenerationConfig(): Record<string, unknown> {
  return {
    responseMimeType: 'application/json',
    responseJsonSchema: geminiResponseSchema(),
    temperature: 0,
    thinkingConfig: { thinkingLevel: 'low' },
  };
}

// ── Mapping provider output → canonical keyframe-analysis v1.0 ──────────────────────────────

export interface GeminiMapping {
  /** Canonical candidate; still to be validated with `KeyframeAnalysisV1`. */
  canonical: Record<string, unknown>;
  sceneTextFlagged: boolean;
  /** `sourceIndex[i]` = index in the provider's `observations` of canonical observation `i`. */
  sourceIndex: number[];
}

const AI_FEATURE_SET: ReadonlySet<string> = new Set(AI_FEATURE_TYPES);

const isRecord = (v: unknown): v is Record<string, unknown> =>
  typeof v === 'object' && v !== null && !Array.isArray(v);

const clamp01 = (n: number) => Math.min(1, Math.max(0, n));

/** Gemini `box_2d` [ymin, xmin, ymax, xmax] on 0–1000 → canonical [x0, y0, x1, y1] on 0…1, or null. */
export function boxToRegionHint(box: unknown): { space: 'normalized_oriented_image'; bbox: number[] } | null {
  if (!Array.isArray(box) || box.length !== 4) return null;
  if (!box.every((n): n is number => typeof n === 'number' && Number.isFinite(n))) return null;
  const [ymin, xmin, ymax, xmax] = box.map((n) => clamp01(n / 1000)) as [number, number, number, number];
  if (!(xmin < xmax && ymin < ymax)) return null; // swapped or degenerate
  return { space: 'normalized_oriented_image', bbox: [xmin, ymin, xmax, ymax] };
}

function mapAttributes(featureType: AiFeatureType, attrs: unknown): Record<string, unknown> {
  if (!isRecord(attrs)) return {};
  const out: Record<string, unknown> = {};
  for (const key of APPLICABLE_ATTRIBUTES[featureType]) {
    if (!Object.hasOwn(attrs, key) || attrs[key] === undefined) continue;
    const value = attrs[key];
    out[key] =
      key === 'visibleStepCount'
        ? Number.isInteger(value) && (value as number) >= MIN_STEP_COUNT && (value as number) <= MAX_STEP_COUNT
          ? value
          : null
        : value;
  }
  return out;
}

function mapLimitations(limitations: unknown): unknown[] {
  if (!Array.isArray(limitations)) return [];
  return [...new Set(limitations)].slice(0, MAX_LIMITATIONS);
}

/**
 * Pure mapping of Gemini's provider-facing output to the canonical shape (07 §5.5 step 2).
 * Drops: observations whose featureType is not an AI feature type, attributes that do not apply
 * to the feature type (this includes every human-only attribute and unknown keys), repeated
 * limitations. Converts `box_2d`; `visibleStepCount` outside 1–60 → null; truncates to 20
 * observations and 6 limitations. Values are left for `KeyframeAnalysisV1` to judge.
 */
export function mapGeminiOutput(output: unknown): GeminiMapping {
  const out = isRecord(output) ? output : {};
  const sourceIndex: number[] = [];
  let observations: unknown = out.observations;
  if (Array.isArray(out.observations)) {
    const mapped: unknown[] = [];
    out.observations.forEach((o: unknown, i) => {
      if (mapped.length >= MAX_OBSERVATIONS) return;
      if (isRecord(o)) {
        if (typeof o.featureType !== 'string' || !AI_FEATURE_SET.has(o.featureType)) return;
        const featureType = o.featureType as AiFeatureType;
        mapped.push({
          featureType,
          visibility: o.visibility,
          regionHint: boxToRegionHint(o.box_2d),
          attributes: mapAttributes(featureType, o.attributes),
          limitations: mapLimitations(o.limitations),
        });
      } else {
        mapped.push(o); // not an object: left for validation to reject
      }
      sourceIndex.push(i);
    });
    observations = mapped;
  }
  return {
    canonical: {
      schemaVersion: ANALYSIS_SCHEMA_VERSION,
      sceneType: out.sceneType,
      sceneQuality: out.sceneQuality,
      observations,
    },
    sceneTextFlagged: out.sceneTextLooksLikeInstructions === true,
    sourceIndex,
  };
}

/** Canonical result for a safety block or empty output; the service answers ANALYSIS_DECLINED. */
export function declinedCanonical(): KeyframeAnalysisV1 {
  return { schemaVersion: ANALYSIS_SCHEMA_VERSION, sceneType: 'other', sceneQuality: 'not_relevant', observations: [] };
}

// ── REST types (subset of generateContent) ──────────────────────────────────────────────────

interface GeminiPart {
  text?: string;
  thought?: boolean;
  thoughtSignature?: string;
  inlineData?: { mimeType: string; data: string };
}
interface GeminiContent {
  role: 'user' | 'model';
  parts: GeminiPart[];
}
interface GeminiCandidate {
  content?: { role?: string; parts?: GeminiPart[] };
  finishReason?: string;
}
interface GeminiResponse {
  candidates?: GeminiCandidate[];
  promptFeedback?: { blockReason?: string };
  usageMetadata?: { promptTokenCount?: number; candidatesTokenCount?: number; thoughtsTokenCount?: number };
}

const BLOCK_FINISH_REASONS: ReadonlySet<string> = new Set([
  'SAFETY',
  'PROHIBITED_CONTENT',
  'BLOCKLIST',
  'SPII',
  'IMAGE_SAFETY',
  'IMAGE_PROHIBITED_CONTENT',
  'RECITATION',
]);

/** 408/429/5xx are transient; other statuses (400/401/403/404 …) are configuration errors. */
const isRetryableStatus = (status: number) => status === 408 || status === 429 || status >= 500;

/** Retry only if this much deadline is left after the jitter. */
const RETRY_MIN_REMAINING_MS = 2_000;
/** Repair only if this much deadline is left (07 §5.7). */
const REPAIR_MIN_REMAINING_MS = 4_000;
const MAX_REPORTED_ISSUES = 10;

type Attempt =
  | { ok: true; canonical: KeyframeAnalysisV1; parsed: unknown; flagged: boolean }
  | { ok: false; error: string; raw: unknown };

function stripCodeFence(text: string): string {
  const m = /^\s*```(?:json)?\s*([\s\S]*?)\s*```\s*$/i.exec(text);
  return m ? m[1]! : text;
}

function readOutput(text: string): Attempt {
  let parsed: unknown;
  try {
    parsed = JSON.parse(stripCodeFence(text));
  } catch {
    return { ok: false, error: 'The output was not valid JSON.', raw: text };
  }
  const mapping = mapGeminiOutput(parsed);
  const result = KeyframeAnalysisV1.safeParse(mapping.canonical);
  if (!result.success) {
    const issues = result.error.issues.slice(0, MAX_REPORTED_ISSUES).map((issue) => {
      // Report paths in the provider's terms: canonical observation i is provider observation sourceIndex[i].
      const path = issue.path.map((seg, i) =>
        i === 1 && issue.path[0] === 'observations' && typeof seg === 'number' ? (mapping.sourceIndex[seg] ?? seg) : seg,
      );
      return `${path.map(String).join('.') || '(root)'}: ${issue.message}`;
    });
    return { ok: false, error: issues.join('; '), raw: parsed };
  }
  return { ok: true, canonical: result.data, parsed, flagged: mapping.sceneTextFlagged };
}

function repairTurn(error: string): GeminiContent {
  return {
    role: 'user',
    parts: [
      {
        text:
          `Your previous output did not match the required schema: ${error}\n` +
          'Return the corrected JSON object only, following all of your instructions.',
      },
    ],
  };
}

// ── Adapter ─────────────────────────────────────────────────────────────────────────────────

export interface GeminiProviderOptions {
  apiKey: string;
  /** Pinned model id, e.g. `gemini-4-hydrogen` (config `GEMINI_MODEL`). */
  model: string;
  fetch?: typeof fetch;
  baseUrl?: string;
  pricing?: GeminiPricing;
}

export class GeminiAnalysisProvider implements KeyframeAnalysisProvider {
  readonly id = 'gemini' as const;
  readonly model: string;
  /** ECMAScript-private so the key never shows up when the instance is logged or serialised. */
  readonly #apiKey: string;
  readonly #fetch: typeof fetch;
  readonly #url: string;
  readonly #pricing: GeminiPricing;

  constructor(opts: GeminiProviderOptions) {
    this.#apiKey = opts.apiKey;
    this.model = opts.model;
    this.#fetch = opts.fetch ?? ((input, init) => fetch(input, init));
    const base = (opts.baseUrl ?? 'https://generativelanguage.googleapis.com').replace(/\/+$/, '');
    this.#url = `${base}/v1beta/models/${encodeURIComponent(opts.model)}:generateContent`;
    this.#pricing = opts.pricing ?? defaultGeminiPricing(opts.model);
  }

  readiness(): ReadinessCheckStatus {
    // No network probe: readiness must stay cheap and must not spend tokens.
    return this.#apiKey ? 'ok' : 'error';
  }

  async analyze(input: KeyframeInput, ctx: { signal: AbortSignal; deadlineMs: number }): Promise<ProviderResult> {
    ctx.signal.throwIfAborted();
    const started = performance.now();
    const deadlineAt = started + ctx.deadlineMs;
    const remaining = () => deadlineAt - performance.now();

    const systemInstruction = { parts: [{ text: loadPrompt(input.promptVersion) }] };
    const generationConfig = buildGenerationConfig();
    const contents: GeminiContent[] = [
      {
        role: 'user',
        parts: [
          { inlineData: { mimeType: 'image/jpeg', data: input.jpeg.toString('base64') } },
          { text: buildUserTurn(input.checkpointTypeHint) },
        ],
      },
    ];
    const usage: ProviderResult['usage'] = {};
    const finish = (canonical: KeyframeAnalysisV1, raw: unknown, sceneTextFlagged: boolean): ProviderResult => ({
      canonical,
      raw,
      model: this.model,
      usage,
      latencyMs: performance.now() - started,
      sceneTextFlagged,
      ...(usage.inputTokens !== undefined || usage.outputTokens !== undefined
        ? { costEstimateMicroUsd: estimateCostMicroUsd(usage, this.#pricing) }
        : {}),
    });

    for (let repairs = 0; ; repairs++) {
      const response = await this.#generate({ systemInstruction, contents, generationConfig }, ctx.signal, remaining);
      addUsage(usage, response.usageMetadata);

      const candidate = response.candidates?.[0];
      const blockReason = response.promptFeedback?.blockReason;
      if (blockReason || !candidate || (candidate.finishReason && BLOCK_FINISH_REASONS.has(candidate.finishReason))) {
        return finish(declinedCanonical(), { declined: blockReason ?? candidate?.finishReason ?? 'NO_CANDIDATES' }, false);
      }
      const answerParts = (candidate.content?.parts ?? []).filter((p) => !p.thought);
      const text = answerParts.map((p) => p.text ?? '').join('');
      if (!text.trim() && candidate.finishReason !== 'MAX_TOKENS') {
        return finish(declinedCanonical(), { declined: 'EMPTY_OUTPUT' }, false);
      }

      const attempt = readOutput(text);
      if (attempt.ok) return finish(attempt.canonical, attempt.parsed, attempt.flagged);

      if (repairs >= 1 || remaining() <= REPAIR_MIN_REMAINING_MS) {
        throw new InvalidProviderOutputError('Gemini output failed validation.', attempt.raw);
      }
      // One repair: the model's own previous turn (with its thought signature, if any) + the error.
      contents.push({ role: 'model', parts: answerParts.length > 0 ? answerParts : [{ text }] }, repairTurn(attempt.error));
    }
  }

  /**
   * One structured-output call for another prompt family (Live 2.0, `live/`): image + text in, parsed JSON out.
   * Same transport, retry and key handling as `analyze`; no repair turn (a live frame is cheap to drop).
   * Returns `declined` for safety blocks / empty output. Throws ProviderUnavailableError /
   * InvalidProviderOutputError (unparseable JSON) like `analyze`.
   */
  async generateStructured(
    input: { systemInstruction: string; userText: string; jpeg: Buffer; responseJsonSchema: Record<string, unknown> },
    ctx: { signal: AbortSignal; deadlineMs: number },
  ): Promise<{ parsed: unknown; declined?: string; model: string; usage: ProviderResult['usage']; latencyMs: number; costEstimateMicroUsd?: number }> {
    ctx.signal.throwIfAborted();
    const started = performance.now();
    const deadlineAt = started + ctx.deadlineMs;
    const body = {
      systemInstruction: { parts: [{ text: input.systemInstruction }] },
      contents: [
        {
          role: 'user',
          parts: [{ inlineData: { mimeType: 'image/jpeg', data: input.jpeg.toString('base64') } }, { text: input.userText }],
        },
      ],
      generationConfig: { ...buildGenerationConfig(), responseJsonSchema: input.responseJsonSchema },
    };
    const response = await this.#generate(body, ctx.signal, () => deadlineAt - performance.now());
    const usage: ProviderResult['usage'] = {};
    addUsage(usage, response.usageMetadata);
    const base = {
      model: this.model,
      usage,
      latencyMs: performance.now() - started,
      ...(usage.inputTokens !== undefined || usage.outputTokens !== undefined
        ? { costEstimateMicroUsd: estimateCostMicroUsd(usage, this.#pricing) }
        : {}),
    };
    const candidate = response.candidates?.[0];
    const blockReason = response.promptFeedback?.blockReason;
    if (blockReason || !candidate || (candidate.finishReason && BLOCK_FINISH_REASONS.has(candidate.finishReason))) {
      return { ...base, parsed: null, declined: blockReason ?? candidate?.finishReason ?? 'NO_CANDIDATES' };
    }
    const text = (candidate.content?.parts ?? []).filter((p) => !p.thought).map((p) => p.text ?? '').join('');
    if (!text.trim()) return { ...base, parsed: null, declined: 'EMPTY_OUTPUT' };
    try {
      return { ...base, parsed: JSON.parse(stripCodeFence(text)) };
    } catch {
      throw new InvalidProviderOutputError('Gemini live output was not valid JSON.', text);
    }
  }

  /** One generateContent call with at most one jittered retry for 408/429/5xx/network errors. */
  async #generate(body: unknown, signal: AbortSignal, remaining: () => number): Promise<GeminiResponse> {
    for (let attempt = 0; ; attempt++) {
      let res: Response;
      try {
        res = await this.#fetch(this.#url, {
          method: 'POST',
          headers: { 'content-type': 'application/json', 'x-goog-api-key': this.#apiKey },
          body: JSON.stringify(body),
          signal,
        });
      } catch (e) {
        if (signal.aborted) throw e; // the service maps an aborted call to analysis_timeout
        if (attempt === 0 && (await backoff(signal, remaining))) continue;
        throw new ProviderUnavailableError('Gemini request failed (network error).');
      }

      if (res.ok) {
        try {
          return (await res.json()) as GeminiResponse;
        } catch (e) {
          if (signal.aborted) throw e;
          throw new ProviderUnavailableError('Gemini returned an unreadable response.');
        }
      }

      // Never echo the body: it may quote the request.
      await res.body?.cancel().catch(() => undefined);
      if (isRetryableStatus(res.status) && attempt === 0 && (await backoff(signal, remaining))) continue;
      throw new ProviderUnavailableError(`Gemini request failed (HTTP ${res.status}).`);
    }
  }
}

/** Waits 250–750 ms if the deadline leaves room for another call afterwards; false = no retry. */
async function backoff(signal: AbortSignal, remaining: () => number): Promise<boolean> {
  const delay = 250 + Math.random() * 500;
  if (remaining() - delay < RETRY_MIN_REMAINING_MS) return false;
  await sleep(delay, undefined, { signal });
  return true;
}

function addUsage(usage: ProviderResult['usage'], meta: GeminiResponse['usageMetadata']): void {
  if (!meta) return;
  if (typeof meta.promptTokenCount === 'number') usage.inputTokens = (usage.inputTokens ?? 0) + meta.promptTokenCount;
  const out = (meta.candidatesTokenCount ?? 0) + (meta.thoughtsTokenCount ?? 0);
  if (typeof meta.candidatesTokenCount === 'number' || typeof meta.thoughtsTokenCount === 'number') {
    usage.outputTokens = (usage.outputTokens ?? 0) + out;
  }
}
