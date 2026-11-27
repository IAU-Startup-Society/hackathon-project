/**
 * Keyframe analysis provider seam (07 §5.6, ADR-005). Adapters (Gemini in Phase 02) turn
 * one upright, metadata-stripped JPEG into the canonical `keyframe-analysis` v1.0 output;
 * the server validates and post-processes it (analysis.service.ts). No provider code here
 * ever publishes anything: results are private suggestions until a person confirms them.
 */
import type {
  AnalysisProvider as AnalysisProviderId,
  CheckpointType,
  KeyframeAnalysisV1,
  ReadinessCheckStatus,
} from '@accesslens/contracts';

export interface KeyframeInput {
  /** Upright JPEG as uploaded (metadata stripping and storage arrive with media in Phase 02). */
  jpeg: Buffer;
  width: number;
  height: number;
  checkpointTypeHint?: CheckpointType;
  promptVersion: string;
}

export interface ProviderResult {
  /** Unvalidated provider output mapped to the canonical shape; the service validates it. */
  canonical: unknown;
  raw: unknown;
  model: string;
  usage: { inputTokens?: number; outputTokens?: number };
  latencyMs: number;
}

export interface KeyframeAnalysisProvider {
  readonly id: AnalysisProviderId;
  /** For /v1/ready (contract D7). Never exposes keys. */
  readiness(): ReadinessCheckStatus;
  analyze(input: KeyframeInput, ctx: { signal: AbortSignal; deadlineMs: number }): Promise<ProviderResult>;
}

export const ANALYSIS_PROVIDER = Symbol('ANALYSIS_PROVIDER');

/** Thrown by adapters for 429/5xx/network failures → 503 analysis_provider_unavailable. */
export class ProviderUnavailableError extends Error {
  override name = 'ProviderUnavailableError';
}

export type { KeyframeAnalysisV1 };
