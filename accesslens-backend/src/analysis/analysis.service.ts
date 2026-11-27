import { Inject, Injectable, Logger } from '@nestjs/common';
import {
  ANALYSIS_DEADLINE_MS,
  ANALYSIS_PROMPT_VERSION,
  ANALYSIS_SCHEMA_VERSION,
  type AnalysisNotice,
  type CanonicalObservation,
  type FeatureType,
  type KeyframeAnalysisResponse,
  KeyframeAnalysisV1,
  NOT_SEEN_CHECKLIST,
} from '@accesslens/contracts';
import { uuidv7 } from '../common/ids.js';
import { ProblemException } from '../common/problem/problem.js';
import {
  ANALYSIS_PROVIDER,
  type KeyframeAnalysisProvider,
  type KeyframeInput,
  ProviderUnavailableError,
} from './provider.js';

/** Boxes smaller than 0.5 % of the image cannot be anchored reliably (07 §5.5). */
const MIN_BOX_AREA = 0.005;

@Injectable()
export class AnalysisService {
  private readonly logger = new Logger(AnalysisService.name);

  constructor(@Inject(ANALYSIS_PROVIDER) private readonly provider: KeyframeAnalysisProvider) {}

  get providerId(): string {
    return this.provider.id;
  }

  /** Synchronous analysis with the ADR-012 deadline, validation and post-rules (07 §5.5, §5.7). */
  async analyze(input: Omit<KeyframeInput, 'promptVersion'>): Promise<KeyframeAnalysisResponse> {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(new Error('deadline')), ANALYSIS_DEADLINE_MS);
    let result;
    try {
      result = await this.provider.analyze(
        { ...input, promptVersion: ANALYSIS_PROMPT_VERSION },
        { signal: controller.signal, deadlineMs: ANALYSIS_DEADLINE_MS },
      );
    } catch (e) {
      if (controller.signal.aborted) throw new ProblemException('analysis_timeout');
      if (e instanceof ProviderUnavailableError) {
        throw new ProblemException('analysis_provider_unavailable', 'The analysis service is not available.');
      }
      throw e;
    } finally {
      clearTimeout(timer);
    }

    const parsed = KeyframeAnalysisV1.safeParse(result.canonical);
    if (!parsed.success) {
      this.logger.warn({ provider: this.provider.id, issues: parsed.error.issues.length }, 'Invalid provider output');
      throw new ProblemException('analysis_invalid_output');
    }
    return this.toResponse(parsed.data, result.model, result.latencyMs);
  }

  private toResponse(canonical: KeyframeAnalysisV1, model: string, latencyMs: number): KeyframeAnalysisResponse {
    const observations = canonical.observations.map((o) => ({
      id: uuidv7(),
      featureType: o.featureType as FeatureType,
      visibility: o.visibility,
      regionHint: cleanRegion(o.regionHint),
      attributes: o.attributes,
      limitations: o.limitations,
      origin: 'ai_suggested' as const,
      reviewState: 'suggested' as const,
      publicationState: 'private' as const,
    }));
    const reported = new Set<string>(canonical.observations.map((o) => o.featureType));
    // Server-computed, never proof of absence (07 §5.5 step 5).
    const notSeenInFrame: FeatureType[] = NOT_SEEN_CHECKLIST.filter((f) => !reported.has(f));
    const notices: AnalysisNotice[] = [];
    if (notSeenInFrame.length > 0) notices.push('ABSENCE_NOT_DETERMINABLE');
    if (observations.length > 0) notices.push('AI_SUGGESTIONS_NEED_CONFIRMATION');
    else notices.push('ANALYSIS_DECLINED');

    return {
      frameId: uuidv7(),
      analysisId: uuidv7(),
      status: 'succeeded',
      provider: this.provider.id,
      model,
      promptVersion: ANALYSIS_PROMPT_VERSION,
      schemaVersion: ANALYSIS_SCHEMA_VERSION,
      isFixture: this.provider.id === 'fixture',
      latencyMs: Math.max(0, Math.round(latencyMs)),
      sceneType: canonical.sceneType,
      sceneQuality: canonical.sceneQuality,
      observations,
      notSeenInFrame,
      notices,
    };
  }
}

/** Invalid or too-small boxes become null (07 §5.5 step 3). */
export function cleanRegion(region: CanonicalObservation['regionHint']): CanonicalObservation['regionHint'] {
  if (!region) return null;
  const [x0, y0, x1, y1] = region.bbox as [number, number, number, number];
  const valid = x0 >= 0 && y0 >= 0 && x1 <= 1 && y1 <= 1 && x0 < x1 && y0 < y1;
  if (!valid || (x1 - x0) * (y1 - y0) < MIN_BOX_AREA) return null;
  return { space: region.space, bbox: [x0, y0, x1, y1] };
}
