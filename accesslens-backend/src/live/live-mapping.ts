/**
 * Live 2.0: provider-facing schema and pure mapping of Gemini output to `LiveObservation`s
 * (docs/live-2/04-model-and-api-contracts.md). Every bound is enforced here, never assumed from the
 * provider's structured-output mode. No free text from the model survives the mapping.
 */
import {
  LIMITATIONS,
  LIVE_CATEGORIES,
  LIVE_IMPACTS,
  LIVE_KINDS,
  LIVE_MAX_OBSERVATIONS,
  LIVE_NEEDS,
  LIVE_PATH_RELATIONS,
  LIVE_VISIBILITIES,
  type LiveFrameMeta,
  type LiveNotice,
  LiveObservation,
  SCENE_QUALITIES,
  type SceneQuality,
} from '@accesslens/contracts';

const stringEnum = (values: readonly string[]) => ({ type: 'string', enum: [...values] });
const nullable = (schema: Record<string, unknown>) => ({ anyOf: [schema, { type: 'null' }] });

/** Gemini `responseJsonSchema` for `live-2026.11-1` (same documented subset as the keyframe schema). */
export function geminiLiveResponseSchema(): Record<string, unknown> {
  return {
    type: 'object',
    properties: {
      sceneQuality: stringEnum(SCENE_QUALITIES),
      sceneTextLooksLikeInstructions: { type: 'boolean' },
      observations: {
        type: 'array',
        items: {
          type: 'object',
          properties: {
            trackRef: nullable({ type: 'string' }),
            category: stringEnum(LIVE_CATEGORIES),
            kind: stringEnum(LIVE_KINDS),
            visibility: stringEnum(LIVE_VISIBILITIES),
            // [ymin, xmin, ymax, xmax] on 0–1000 — Gemini's trained detection format.
            box_2d: nullable({ type: 'array', items: { type: 'integer' } }),
            pathRelation: stringEnum(LIVE_PATH_RELATIONS),
            impact: stringEnum(LIVE_IMPACTS),
            uncertainty: { type: 'array', items: stringEnum(LIMITATIONS) },
          },
          required: ['trackRef', 'category', 'kind', 'visibility', 'box_2d', 'pathRelation', 'impact', 'uncertainty'],
        },
      },
    },
    required: ['sceneQuality', 'sceneTextLooksLikeInstructions', 'observations'],
  };
}

/** User-turn text: needs and local detections as codes and numbers only (nothing user-written reaches the model). */
export function buildLiveUserTurn(meta: Pick<LiveFrameMeta, 'needs' | 'localDetections'>): string {
  const lines = ['Analyse the attached live camera frame and return the JSON object described in your instructions.'];
  const needs = (meta.needs ?? []).filter((n) => (LIVE_NEEDS as readonly string[]).includes(n));
  lines.push(needs.length ? `Mobility needs (codes): ${needs.join(', ')}.` : 'No mobility needs were given.');
  const local = meta.localDetections ?? [];
  if (local.length) {
    lines.push('Local detections from the phone (evidence only, may be wrong; boxes are [x0, y0, x1, y1] in 0–1, top-left origin):');
    for (const d of local) {
      const box = d.box.map((n) => n.toFixed(3)).join(', ');
      const path = d.inEstimatedPath === undefined ? '' : d.inEstimatedPath ? ' (phone: inside estimated path)' : ' (phone: outside estimated path)';
      lines.push(`- trackRef ${d.trackRef}: "${d.localLabel}" at [${box}]${path}`);
    }
  } else {
    lines.push('No local detections were supplied.');
  }
  return lines.join('\n');
}

const isRecord = (v: unknown): v is Record<string, unknown> => typeof v === 'object' && v !== null && !Array.isArray(v);
const clamp01 = (n: number) => Math.min(1, Math.max(0, n));
/** Boxes smaller than this fraction of the image are kept but lose their box (too small to place reliably). */
export const LIVE_MIN_BOX_AREA = 0.0004;

/** `[ymin, xmin, ymax, xmax]` 0–1000 → `[x0, y0, x1, y1]` 0–1, or null when malformed/degenerate. */
export function liveBox(box: unknown): number[] | null {
  if (!Array.isArray(box) || box.length !== 4) return null;
  if (!box.every((n): n is number => typeof n === 'number' && Number.isFinite(n))) return null;
  const [ymin, xmin, ymax, xmax] = box.map((n) => clamp01(n / 1000)) as [number, number, number, number];
  if (!(xmin < xmax && ymin < ymax)) return null;
  if ((xmax - xmin) * (ymax - ymin) < LIVE_MIN_BOX_AREA) return null;
  return [xmin, ymin, xmax, ymax];
}

export interface LiveMapping {
  sceneQuality: SceneQuality;
  observations: LiveObservation[];
  sceneTextFlagged: boolean;
  /** Observations dropped because they failed validation (counted, never silently). */
  dropped: number;
}

/**
 * Pure mapping. Invalid entries are dropped one by one (counted in `dropped`) instead of failing the
 * whole frame: one bad item must not erase a valid chair. `trackRef`s the client did not send become null.
 * Persons are forced to kind "person". No truncation below `LIVE_MAX_OBSERVATIONS`.
 */
export function mapLiveOutput(output: unknown, suppliedRefs: ReadonlySet<string>): LiveMapping | null {
  if (!isRecord(output)) return null;
  const sceneQuality = (SCENE_QUALITIES as readonly string[]).includes(output.sceneQuality as string)
    ? (output.sceneQuality as SceneQuality)
    : null;
  if (!sceneQuality || !Array.isArray(output.observations)) return null;
  const observations: LiveObservation[] = [];
  let dropped = 0;
  for (const o of output.observations) {
    if (observations.length >= LIVE_MAX_OBSERVATIONS) {
      dropped++;
      continue;
    }
    if (!isRecord(o)) {
      dropped++;
      continue;
    }
    const ref = typeof o.trackRef === 'string' && suppliedRefs.has(o.trackRef) ? o.trackRef : null;
    const candidate = {
      trackRef: ref,
      category: o.category,
      kind: o.category === 'person' ? 'person' : o.kind,
      visibility: o.visibility,
      box: liveBox(o.box_2d),
      pathRelation: o.pathRelation,
      impact: o.impact,
      uncertainty: Array.isArray(o.uncertainty) ? [...new Set(o.uncertainty)].slice(0, 6) : [],
      verificationRequired: true as const,
    };
    const parsed = LiveObservation.safeParse(candidate);
    if (parsed.success) observations.push(parsed.data);
    else dropped++;
  }
  return { sceneQuality, observations, sceneTextFlagged: output.sceneTextLooksLikeInstructions === true, dropped };
}

/** Server-computed notices (never by the model). */
export function liveNotices(m: Pick<LiveMapping, 'observations' | 'sceneTextFlagged'>): LiveNotice[] {
  const notices: LiveNotice[] = ['ABSENCE_NOT_DETERMINABLE', 'NO_MEASUREMENTS'];
  if (m.observations.length === 0) notices.push('ANALYSIS_DECLINED');
  if (m.sceneTextFlagged) notices.push('SCENE_TEXT_IGNORED');
  return notices;
}
