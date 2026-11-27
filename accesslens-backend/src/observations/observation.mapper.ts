/** Row ↔ contract mapping for observations (06 §4.6 ↔ contract `Observation`, `SuggestedObservation`). */
import {
  type FeatureAttributes,
  type FeatureType,
  type FeatureVisibility,
  type Limitation,
  type Observation,
  type ObservationAttributes,
  type PlacementMethod,
  type SuggestedObservation,
} from '@accesslens/contracts';
import type { observations } from '../db/schema-lens.js';

export type ObservationRow = typeof observations.$inferSelect;

const iso = (d: Date | null) => (d ? d.toISOString() : null);

export function toObservation(row: ObservationRow, placementMethod: PlacementMethod | null = null): Observation {
  return {
    id: row.id,
    placeId: row.placeId,
    checkpointId: row.checkpointId,
    scanId: row.scanId,
    evidenceFrameId: row.regionHint?.evidenceFrameId ?? row.scanFrameId ?? null,
    analysisId: row.aiAnalysisId,
    featureType: row.featureType as FeatureType,
    visibility: (row.aiVisibility as FeatureVisibility | null) ?? null,
    regionHint: row.regionHint ? { space: 'normalized_oriented_image', bbox: row.regionHint.bbox } : null,
    regionSource: row.regionHint?.source ?? null,
    attributes: row.attributes as ObservationAttributes,
    limitations: row.aiLimitations as Limitation[],
    origin: row.origin as Observation['origin'],
    reviewState: row.reviewState as Observation['reviewState'],
    publicationState: row.visibility as Observation['publicationState'],
    temporalClass: row.temporalClass as Observation['temporalClass'],
    observedAt: row.observedAt.toISOString(),
    confirmedAt: iso(row.confirmedAt),
    publishedAt: iso(row.publishedAt),
    placementMethod,
    isFixture: row.isFixture,
  };
}

/** The analysis response shape (frozen v0). Only the visual attributes the model may report. */
export function toSuggested(row: ObservationRow): SuggestedObservation {
  const visual = [
    'visibleStepCount',
    'allStepsVisible',
    'handrailLeft',
    'handrailRight',
    'sides',
    'doorOperation',
    'condition',
    'kind',
    'blocksPassage',
  ] as const;
  const attrs: Record<string, unknown> = {};
  for (const k of visual) if (k in row.attributes) attrs[k] = row.attributes[k];
  return {
    id: row.id,
    featureType: row.featureType as FeatureType,
    visibility: (row.aiVisibility as FeatureVisibility | null) ?? 'uncertain',
    regionHint: row.regionHint ? { space: 'normalized_oriented_image', bbox: row.regionHint.bbox } : null,
    attributes: attrs as FeatureAttributes,
    limitations: row.aiLimitations as Limitation[],
    origin: row.origin as SuggestedObservation['origin'],
    reviewState: row.reviewState as SuggestedObservation['reviewState'],
    publicationState: row.visibility as SuggestedObservation['publicationState'],
  };
}
