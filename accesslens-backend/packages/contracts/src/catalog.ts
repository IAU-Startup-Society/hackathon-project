/** `GET /v1/catalog` (07 §4.2): everything clients need to render profile forms and labels. Added in Phase 03. */
import { z } from 'zod';
import { CheckpointType } from './registry.js';
import { Importance, ProfileDoorOperation, ProfileParameterKey, RequirementId } from './suitability.js';

export const CatalogRequirement = z.object({
  id: RequirementId,
  scope: z.enum(['entrance', 'route', 'facility', 'place']),
  parameters: z.array(ProfileParameterKey),
  /** Editor group (04 §5.2). */
  group: z.enum(['getting_in', 'moving_inside', 'facilities']),
  labelKey: z.string(),
  /** English fallback for clients without a translation for `labelKey`. */
  defaultLabel: z.string(),
}).meta({ id: 'CatalogRequirement' });

export const CatalogTemplate = z.object({
  key: z.string(),
  labelKey: z.string(),
  defaultLabel: z.string(),
  settings: z.object(Object.fromEntries(
    ['R01', 'R02', 'R03', 'R04', 'R05', 'R06', 'R07', 'R08', 'R09', 'R10', 'R11', 'R12', 'R13', 'R14'].map((id) => [id, Importance]),
  ) as Record<RequirementId, typeof Importance>),
  parameters: z.object({
    maxSteps: z.number().int().nullable(),
    aidClearWidthCm: z.number().nullable(),
    maxRampSlopePercent: z.number().nullable(),
    handrailSides: z.enum(['any', 'both']).nullable(),
    acceptedEntryDoorOperations: z.array(ProfileDoorOperation).nullable(),
    turningDiameterCm: z.number().nullable(),
  }),
}).meta({ id: 'CatalogTemplate' });

export const CatalogFeatureType = z.object({
  key: z.string(),
  temporalClass: z.enum(['structural', 'operational', 'temporary', 'route_check']),
  attributes: z.array(z.string()),
}).meta({ id: 'CatalogFeatureType' });

export const CatalogMitigation = z.object({
  key: z.string(),
  appliesTo: z.array(z.string()),
  labelKey: z.string(),
  defaultLabel: z.string(),
}).meta({ id: 'CatalogMitigation' });

/** Labelled reference values with their jurisdiction — never compliance thresholds (08 §1 rule 5). */
export const CatalogReferenceValue = z.object({
  key: z.string(),
  quantity: z.enum(['ramp_slope', 'door_clear_width', 'route_clear_width', 'turning_diameter']),
  value: z.number(),
  unit: z.enum(['percent', 'cm']),
  ratio: z.string().nullable(),
  jurisdiction: z.enum(['US', 'TR']),
  conditionKey: z.string().nullable(),
  conditionDefault: z.string().nullable(),
  /** Source register id (docs/accesslens/18). */
  sourceId: z.string(),
}).meta({ id: 'CatalogReferenceValue' });

export const Catalog = z.object({
  catalogVersion: z.string(),
  engineVersion: z.string(),
  profileSchemaVersion: z.string(),
  requirements: z.array(CatalogRequirement),
  templates: z.array(CatalogTemplate),
  featureTypes: z.array(CatalogFeatureType),
  checkpointTypes: z.array(CheckpointType),
  mitigations: z.array(CatalogMitigation),
  referenceValues: z.array(CatalogReferenceValue),
}).meta({ id: 'Catalog' });
export type Catalog = z.infer<typeof Catalog>;
