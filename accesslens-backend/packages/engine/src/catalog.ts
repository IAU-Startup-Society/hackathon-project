/**
 * Requirement catalog v1 (`2026.11-1`), templates and reference values (08 §4–5, 07 §4.2).
 * Pure data. Changing anything here that affects results requires a new catalogVersion,
 * updated fixtures and a note in 17 (08 §11).
 */
import type { Importance, ParameterKey, Profile, ProfileParameters, RequirementId, Scope } from './types.js';

export const CATALOG_VERSION = '2026.11-1';
export const PROFILE_SCHEMA_VERSION = '1.0';

export interface RequirementDefinition {
  id: RequirementId;
  scope: Scope;
  /** Parameters this requirement reads; a `null` one makes it inactive (08 §3), except `handrailSides` (defaults to `any`). */
  parameters: ParameterKey[];
  /** Parameters that must be set for the requirement to be evaluated. */
  requiredParameters: ParameterKey[];
  labelKey: string;
  defaultLabel: string;
  /** Turkish label from 08 §4 (clients normally use their own string catalogs). */
  labelTr: string;
  /** Editor group (04 §5.2). */
  group: 'getting_in' | 'moving_inside' | 'facilities';
}

const req = (
  id: RequirementId,
  scope: Scope,
  parameters: ParameterKey[],
  requiredParameters: ParameterKey[],
  group: RequirementDefinition['group'],
  defaultLabel: string,
  labelTr: string,
): RequirementDefinition => ({ id, scope, parameters, requiredParameters, group, labelKey: `req.${id}.label`, defaultLabel, labelTr });

export const REQUIREMENTS: readonly RequirementDefinition[] = [
  req('R01', 'entrance', ['maxSteps'], ['maxSteps'], 'getting_in', 'Steps I can manage at the entrance', 'Girişte çıkabileceğim basamak sayısı'),
  req('R02', 'entrance', ['handrailSides'], [], 'getting_in', 'Handrail on entrance steps', 'Giriş basamaklarında tırabzan'),
  req('R03', 'entrance', ['maxRampSlopePercent'], ['maxRampSlopePercent'], 'getting_in', 'Ramp no steeper than my limit', 'Rampa eğimi sınırımı aşmasın'),
  req('R04', 'entrance', ['aidClearWidthCm'], ['aidClearWidthCm'], 'getting_in', 'Entrance door wide enough', 'Giriş kapısı yeterince geniş'),
  req('R05', 'entrance', ['acceptedEntryDoorOperations'], [], 'getting_in', 'Not a revolving-only entrance', 'Yalnızca döner kapılı giriş olmasın'),
  req('R06', 'place', [], [], 'moving_inside', 'Elevator to other floors', 'Diğer katlara asansör'),
  req('R07', 'facility', [], [], 'facilities', 'Accessible restroom', 'Erişilebilir tuvalet'),
  req('R08', 'facility', ['aidClearWidthCm'], ['aidClearWidthCm'], 'facilities', 'Accessible restroom door wide enough', 'Erişilebilir tuvalet kapısı yeterince geniş'),
  req('R09', 'route', ['aidClearWidthCm'], ['aidClearWidthCm'], 'moving_inside', 'Passages wide enough on the main route', 'Ana güzergâhta geçişler yeterince geniş'),
  req('R10', 'route', [], [], 'moving_inside', 'No reported obstructions on the main route, recently checked', 'Ana güzergâhta bildirilmiş engel yok (yakın zamanda kontrol edildi)'),
  req('R11', 'facility', [], [], 'facilities', 'Seating to rest', 'Dinlenmek için oturma yeri'),
  req('R12', 'route', [], [], 'moving_inside', 'Firm, even surfaces on the main route', 'Ana güzergâhta sağlam ve düz zemin'),
  req('R13', 'entrance', [], [], 'getting_in', 'Automatic or powered door', 'Otomatik veya butonla açılan kapı'),
  req('R14', 'facility', ['turningDiameterCm'], ['turningDiameterCm'], 'facilities', 'Turning space in the accessible restroom', 'Erişilebilir tuvalette dönüş alanı'),
];

export const REQUIREMENT_BY_ID: Readonly<Record<RequirementId, RequirementDefinition>> = Object.fromEntries(
  REQUIREMENTS.map((r) => [r.id, r]),
) as Record<RequirementId, RequirementDefinition>;

export const ENTRANCE_REQUIREMENTS: readonly RequirementId[] = ['R01', 'R02', 'R03', 'R04', 'R05', 'R13'];
export const ROUTE_REQUIREMENTS: readonly RequirementId[] = ['R09', 'R10', 'R12'];
export const FACILITY_REQUIREMENTS: readonly RequirementId[] = ['R07', 'R08', 'R11', 'R14'];
export const PLACE_REQUIREMENTS: readonly RequirementId[] = ['R06'];

/** Importance weights for coverage (08 §8). */
export const IMPORTANCE_WEIGHT = { critical: 3, important: 2, preferred: 1 } as const;

/** Door operations accepted by default: everything except revolving-only (08 §3). */
export const DEFAULT_ACCEPTED_DOOR_OPERATIONS = [
  'automatic_sliding', 'automatic_swing', 'powered_button', 'manual_swing', 'manual_sliding', 'no_door',
] as const;
export const AUTOMATIC_DOOR_OPERATIONS = ['automatic_sliding', 'automatic_swing', 'powered_button'] as const;

// ── Templates (08 §5): provisional starting points, to be validated in co-design ───

export interface TemplateDefinition {
  key: string;
  labelKey: string;
  defaultLabel: string;
  labelTr: string;
  settings: Record<RequirementId, Importance>;
  parameters: Required<ProfileParameters>;
}

type Row = [Importance, Importance, Importance, Importance, Importance, Importance, Importance, Importance, Importance, Importance, Importance, Importance, Importance, Importance];

const settingsOf = (row: Row): Record<RequirementId, Importance> =>
  Object.fromEntries(row.map((imp, i) => [`R${String(i + 1).padStart(2, '0')}`, imp])) as Record<RequirementId, Importance>;

const params = (maxSteps: number | null, handrailSides: 'any' | 'both' = 'any'): Required<ProfileParameters> => ({
  maxSteps,
  // Widths start empty in every template: we do not guess mobility-aid widths (08 §5).
  aidClearWidthCm: null,
  // 1:12 running slope (US 2010 ADA); shown with that label and the Türkiye rise-dependent values.
  maxRampSlopePercent: 8.33,
  handrailSides,
  acceptedEntryDoorOperations: [...DEFAULT_ACCEPTED_DOOR_OPERATIONS],
  turningDiameterCm: 150,
});

const C = 'critical', I = 'important', P = 'preferred', O = 'off';
const tpl = (key: string, defaultLabel: string, labelTr: string, row: Row, parameters: Required<ProfileParameters>): TemplateDefinition => ({
  key, labelKey: `tpl.${key}`, defaultLabel, labelTr, settings: settingsOf(row), parameters,
});

//                                                                                  R01 R02 R03 R04 R05 R06 R07 R08 R09 R10 R11 R12 R13 R14
export const TEMPLATES: readonly TemplateDefinition[] = [
  tpl('manual_wheelchair', 'Manual wheelchair', 'Manuel tekerlekli sandalye',              [C, O, C, C, C, C, I, I, I, I, O, I, P, O], params(0)),
  tpl('powered_wheelchair', 'Powered wheelchair', 'Akülü tekerlekli sandalye',             [C, O, I, C, C, C, I, I, I, I, O, I, P, P], params(0)),
  tpl('walker_rollator', 'Walker / rollator', 'Yürüteç / rolatör',                         [C, O, P, I, C, C, O, O, I, I, I, I, P, O], params(0)),
  tpl('cane', 'Cane', 'Baston',                                                             [O, I, O, O, O, P, O, O, O, O, P, I, O, O], params(null)),
  tpl('crutches', 'Crutches', 'Koltuk değneği',                                             [I, I, P, O, I, I, O, O, O, P, I, I, P, O], params(null, 'both')),
  tpl('limited_stamina_balance', 'Limited stamina / balance', 'Sınırlı dayanıklılık / denge', [I, I, P, O, I, I, O, O, O, P, C, I, P, O], params(null)),
  tpl('stroller', 'Stroller', 'Bebek arabası',                                              [C, O, P, I, C, C, O, O, I, P, O, P, P, O], params(0)),
  tpl('custom', 'Custom', 'Özel',                                                           [O, O, O, O, O, O, O, O, O, O, O, O, O, O], params(null)),
];

export function profileFromTemplate(key: string): Profile | null {
  const t = TEMPLATES.find((x) => x.key === key);
  if (!t) return null;
  return {
    schemaVersion: PROFILE_SCHEMA_VERSION,
    catalogVersion: CATALOG_VERSION,
    templateKey: t.key,
    parameters: { ...t.parameters, acceptedEntryDoorOperations: [...(t.parameters.acceptedEntryDoorOperations ?? [])] },
    settings: { ...t.settings },
  };
}

// ── Feature registry (07 §5.2) as the engine reads it ─────────────────────────

export interface FeatureTypeDefinition {
  key: string;
  temporalClass: 'structural' | 'operational' | 'temporary' | 'route_check';
  attributes: string[];
}

export const FEATURE_TYPE_DEFINITIONS: readonly FeatureTypeDefinition[] = [
  { key: 'entrance', temporalClass: 'structural', attributes: ['stepFreeRoute', 'via'] },
  { key: 'stairs', temporalClass: 'structural', attributes: ['visibleStepCount', 'allStepsVisible', 'handrailLeft', 'handrailRight'] },
  { key: 'step', temporalClass: 'structural', attributes: ['visibleStepCount'] },
  { key: 'threshold', temporalClass: 'structural', attributes: [] },
  { key: 'ramp', temporalClass: 'structural', attributes: ['handrailLeft', 'handrailRight'] },
  { key: 'curb_ramp', temporalClass: 'structural', attributes: [] },
  { key: 'raised_curb', temporalClass: 'structural', attributes: [] },
  { key: 'door', temporalClass: 'structural', attributes: ['doorOperation'] },
  { key: 'handrail', temporalClass: 'structural', attributes: ['sides'] },
  { key: 'elevator', temporalClass: 'structural', attributes: ['status'] },
  { key: 'platform_lift', temporalClass: 'structural', attributes: ['status'] },
  { key: 'escalator', temporalClass: 'structural', attributes: [] },
  { key: 'passage', temporalClass: 'structural', attributes: [] },
  { key: 'passage_narrowing', temporalClass: 'structural', attributes: [] },
  { key: 'surface', temporalClass: 'structural', attributes: ['condition'] },
  { key: 'obstruction', temporalClass: 'temporary', attributes: ['kind', 'blocksPassage'] },
  { key: 'seating', temporalClass: 'structural', attributes: [] },
  { key: 'accessible_restroom', temporalClass: 'structural', attributes: ['designated'] },
  { key: 'accessible_parking', temporalClass: 'structural', attributes: [] },
  { key: 'route_check', temporalClass: 'route_check', attributes: ['clear'] },
  { key: 'place_survey', temporalClass: 'structural', attributes: ['levelCount', 'accessibleRestroomAbsent', 'seatingAbsent'] },
];

export const CHECKPOINT_TYPES = [
  'entrance', 'lobby', 'corridor', 'elevator', 'stairs', 'ramp', 'restroom', 'room', 'seating_area', 'parking', 'outdoor_path', 'other',
] as const;

/** Main-route checkpoint types evaluated by route-scope requirements (08 §6.3: passages are corridors, lobbies, outdoor paths). */
export const ROUTE_CHECKPOINT_TYPES: readonly string[] = ['corridor', 'lobby', 'outdoor_path'];

// ── Mitigations (07 §4.9: curated, conservative) and reference values (08 §5, 01 §5) ───

export const MITIGATIONS = [
  { key: 'signage_to_step_free_entrance', appliesTo: ['step_only_entrance'], labelKey: 'mit.signage_to_step_free_entrance', defaultLabel: 'Add signage to the step-free entrance' },
  { key: 'keep_ramp_clear', appliesTo: ['obstruction'], labelKey: 'mit.keep_ramp_clear', defaultLabel: 'Keep the ramp clear of stored items' },
  { key: 'post_elevator_status', appliesTo: ['elevator_out_of_service'], labelKey: 'mit.post_elevator_status', defaultLabel: 'Post elevator status at each entrance' },
  { key: 'ask_qualified_professional', appliesTo: ['any'], labelKey: 'mit.ask_qualified_professional', defaultLabel: 'Ask a qualified accessibility professional to assess a permanent solution' },
] as const;

export interface ReferenceValue {
  key: string;
  quantity: 'ramp_slope' | 'door_clear_width' | 'route_clear_width' | 'turning_diameter';
  value: number;
  unit: 'percent' | 'cm';
  /** Human-readable ratio for slopes, e.g. "1:12". */
  ratio: string | null;
  jurisdiction: 'US' | 'TR';
  /** Condition under which the reference applies, as a message key (e.g. ramp rise bracket). */
  conditionKey: string | null;
  conditionDefault: string | null;
  sourceId: string;
}

/** Labelled references only — never compliance thresholds (08 §1 rule 5). Source IDs from 18. */
export const REFERENCE_VALUES: readonly ReferenceValue[] = [
  { key: 'ramp_slope_ada_2010', quantity: 'ramp_slope', value: 8.33, unit: 'percent', ratio: '1:12', jurisdiction: 'US', conditionKey: null, conditionDefault: null, sourceId: 'SDG-27' },
  { key: 'ramp_slope_tr_rise_le_15cm', quantity: 'ramp_slope', value: 8.33, unit: 'percent', ratio: '1:12', jurisdiction: 'TR', conditionKey: 'ref.rise_le_15cm', conditionDefault: 'ramp rise up to 15 cm', sourceId: 'SDG-20' },
  { key: 'ramp_slope_tr_rise_16_50cm', quantity: 'ramp_slope', value: 7.14, unit: 'percent', ratio: '1:14', jurisdiction: 'TR', conditionKey: 'ref.rise_16_50cm', conditionDefault: 'ramp rise 16–50 cm', sourceId: 'SDG-20' },
  { key: 'ramp_slope_tr_rise_51_100cm', quantity: 'ramp_slope', value: 6.25, unit: 'percent', ratio: '1:16', jurisdiction: 'TR', conditionKey: 'ref.rise_51_100cm', conditionDefault: 'ramp rise 51–100 cm', sourceId: 'SDG-20' },
  { key: 'ramp_slope_tr_rise_gt_100cm', quantity: 'ramp_slope', value: 5, unit: 'percent', ratio: '1:20', jurisdiction: 'TR', conditionKey: 'ref.rise_gt_100cm', conditionDefault: 'ramp rise over 1 m', sourceId: 'SDG-20' },
  { key: 'door_clear_width_ada_2010', quantity: 'door_clear_width', value: 81.5, unit: 'cm', ratio: null, jurisdiction: 'US', conditionKey: null, conditionDefault: null, sourceId: 'SDG-27' },
  { key: 'door_clear_width_tr_other_doors', quantity: 'door_clear_width', value: 90, unit: 'cm', ratio: null, jurisdiction: 'TR', conditionKey: 'ref.other_doors', conditionDefault: 'doors other than the building entrance', sourceId: 'SDG-20' },
  { key: 'route_clear_width_tr_guide', quantity: 'route_clear_width', value: 90, unit: 'cm', ratio: null, jurisdiction: 'TR', conditionKey: 'ref.accessible_route', conditionDefault: 'accessible route (Ministry guidance)', sourceId: 'SDG-23' },
  { key: 'turning_diameter_tr_guide', quantity: 'turning_diameter', value: 150, unit: 'cm', ratio: null, jurisdiction: 'TR', conditionKey: null, conditionDefault: null, sourceId: 'SDG-23' },
  { key: 'turning_diameter_ada_2010', quantity: 'turning_diameter', value: 152.5, unit: 'cm', ratio: null, jurisdiction: 'US', conditionKey: null, conditionDefault: null, sourceId: 'SDG-27' },
];
