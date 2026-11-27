import { Inject, Injectable, Logger } from '@nestjs/common';
import {
  ANALYSIS_DEADLINE_MS,
  ANALYSIS_PROMPT_VERSION,
  ANALYSIS_SCHEMA_VERSION,
  type AnalysisNotice,
  type AnalysisStatus,
  type FeatureType,
  type KeyframeAnalysisResponse,
  KeyframeAnalysisV1,
  NOT_SEEN_CHECKLIST,
  type ProblemCode,
  type SuggestedObservation,
} from '@accesslens/contracts';
import { uuidv7 } from '../common/ids.js';
import { ProblemException } from '../common/problem/problem.js';
import { postProcess } from './post-process.js';
import {
  ANALYSIS_PROVIDER,
  InvalidProviderOutputError,
  type KeyframeAnalysisProvider,
  type KeyframeInput,
  ProviderUnavailableError,
} from './provider.js';

export { cleanRegion } from './post-process.js';

export interface AnalysisSuccess {
  ok: true;
  /** Validated and post-processed canonical output. */
  canonical: KeyframeAnalysisV1;
  model: string;
  latencyMs: number;
  usage: { inputTokens?: number; outputTokens?: number };
  costEstimateMicroUsd: number;
  sceneTextFlagged: boolean;
  raw: unknown;
}

export interface AnalysisFailure {
  ok: false;
  status: Extract<AnalysisStatus, 'invalid_output' | 'provider_error' | 'timeout'>;
  problem: Extract<ProblemCode, 'analysis_invalid_output' | 'analysis_provider_unavailable' | 'analysis_timeout'>;
  latencyMs: number;
  raw?: unknown;
}

export type AnalysisRun = AnalysisSuccess | AnalysisFailure;

/** Everything needed to build the client response (fresh or replayed from the database). */
export interface ResponseParts {
  frameId: string;
  analysisId: string;
  provider: KeyframeAnalysisResponse['provider'];
  model: string;
  latencyMs: number;
  isFixture: boolean;
  sceneType: KeyframeAnalysisResponse['sceneType'];
  sceneQuality: KeyframeAnalysisResponse['sceneQuality'];
  sceneTextFlagged: boolean;
  observations: SuggestedObservation[];
}

@Injectable()
export class AnalysisService {
  private readonly logger = new Logger(AnalysisService.name);

  constructor(@Inject(ANALYSIS_PROVIDER) private readonly provider: KeyframeAnalysisProvider) {}

  get providerId(): KeyframeAnalysisProvider['id'] {
    return this.provider.id;
  }

  get isFixture(): boolean {
    return this.provider.id === 'fixture';
  }

  /** One provider call with the ADR-012 deadline, then validation and post-rules (07 §5.5, §5.7). Never throws for provider failures. */
  async run(input: Omit<KeyframeInput, 'promptVersion'>, signal?: AbortSignal): Promise<AnalysisRun> {
    const controller = new AbortController();
    const onAbort = () => controller.abort(signal?.reason);
    signal?.addEventListener('abort', onAbort, { once: true });
    const timer = setTimeout(() => controller.abort(new Error('deadline')), ANALYSIS_DEADLINE_MS);
    const started = performance.now();
    const elapsed = () => Math.max(0, Math.round(performance.now() - started));
    let result;
    try {
      result = await this.provider.analyze(
        { ...input, promptVersion: ANALYSIS_PROMPT_VERSION },
        { signal: controller.signal, deadlineMs: ANALYSIS_DEADLINE_MS },
      );
    } catch (e) {
      if (controller.signal.aborted) return { ok: false, status: 'timeout', problem: 'analysis_timeout', latencyMs: elapsed() };
      if (e instanceof InvalidProviderOutputError) {
        return { ok: false, status: 'invalid_output', problem: 'analysis_invalid_output', latencyMs: elapsed(), raw: e.raw };
      }
      if (e instanceof ProviderUnavailableError) {
        this.logger.warn({ provider: this.provider.id, err: e.message }, 'Analysis provider unavailable');
        return { ok: false, status: 'provider_error', problem: 'analysis_provider_unavailable', latencyMs: elapsed() };
      }
      throw e;
    } finally {
      clearTimeout(timer);
      signal?.removeEventListener('abort', onAbort);
    }

    const parsed = KeyframeAnalysisV1.safeParse(result.canonical);
    if (!parsed.success) {
      this.logger.warn({ provider: this.provider.id, issues: parsed.error.issues.length }, 'Invalid provider output');
      return { ok: false, status: 'invalid_output', problem: 'analysis_invalid_output', latencyMs: elapsed(), raw: result.raw };
    }
    return {
      ok: true,
      canonical: postProcess(parsed.data),
      model: result.model,
      latencyMs: Math.max(0, Math.round(result.latencyMs)),
      usage: result.usage,
      costEstimateMicroUsd: this.isFixture ? 0 : Math.max(0, Math.round(result.costEstimateMicroUsd ?? 0)),
      sceneTextFlagged: result.sceneTextFlagged === true,
      raw: result.raw,
    };
  }

  /** Stateless analysis with fresh ids (no persistence). Throws ProblemException on failure. */
  async analyze(input: Omit<KeyframeInput, 'promptVersion'>): Promise<KeyframeAnalysisResponse> {
    const run = await this.run(input);
    if (!run.ok) {
      throw new ProblemException(
        run.problem,
        run.problem === 'analysis_provider_unavailable' ? 'The analysis service is not available.' : undefined,
      );
    }
    return buildResponse({
      frameId: uuidv7(),
      analysisId: uuidv7(),
      provider: this.provider.id,
      model: run.model,
      latencyMs: run.latencyMs,
      isFixture: this.isFixture,
      sceneType: run.canonical.sceneType,
      sceneQuality: run.canonical.sceneQuality,
      sceneTextFlagged: run.sceneTextFlagged,
      observations: run.canonical.observations.map((o) => ({
        id: uuidv7(),
        featureType: o.featureType as FeatureType,
        visibility: o.visibility,
        regionHint: o.regionHint,
        attributes: o.attributes,
        limitations: o.limitations,
        origin: 'ai_suggested',
        reviewState: 'suggested',
        publicationState: 'private',
      })),
    });
  }
}

/** The 200 body of analyzeFrame; `notSeenInFrame` and notices are computed here, never by the model. */
export function buildResponse(p: ResponseParts): KeyframeAnalysisResponse {
  const reported = new Set<string>(p.observations.map((o) => o.featureType));
  // Server-computed, never proof of absence (07 §5.5 step 5).
  const notSeenInFrame: FeatureType[] = NOT_SEEN_CHECKLIST.filter((f) => !reported.has(f));
  const notices: AnalysisNotice[] = [];
  if (notSeenInFrame.length > 0) notices.push('ABSENCE_NOT_DETERMINABLE');
  if (p.observations.length > 0) notices.push('AI_SUGGESTIONS_NEED_CONFIRMATION');
  else notices.push('ANALYSIS_DECLINED');
  if (p.sceneTextFlagged) notices.push('SCENE_TEXT_IGNORED');
  return {
    frameId: p.frameId,
    analysisId: p.analysisId,
    status: 'succeeded',
    provider: p.provider,
    model: p.model,
    promptVersion: ANALYSIS_PROMPT_VERSION,
    schemaVersion: ANALYSIS_SCHEMA_VERSION,
    isFixture: p.isFixture,
    latencyMs: p.latencyMs,
    sceneType: p.sceneType,
    sceneQuality: p.sceneQuality,
    observations: p.observations,
    notSeenInFrame,
    notices,
  };
}
