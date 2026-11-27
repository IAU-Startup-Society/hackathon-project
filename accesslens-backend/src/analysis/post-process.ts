/**
 * Server post-rules on validated canonical output (07 §5.5 step 3). Pure functions.
 * Adapters already map provider formats; these rules hold whatever the provider.
 */
import {
  type CanonicalObservation,
  FEATURE_ATTRIBUTE_KEYS,
  type FeatureType,
  HUMAN_ONLY_ATTRIBUTES,
  type KeyframeAnalysisV1,
} from '@accesslens/contracts';

/** Boxes smaller than 0.5 % of the image cannot be anchored reliably (07 §5.5). */
export const MIN_BOX_AREA = 0.005;
/** Same feature type with box IoU above this is one feature (07 §5.5). */
export const DUPLICATE_IOU = 0.7;

type Region = CanonicalObservation['regionHint'];

/** Invalid or too-small boxes become null. */
export function cleanRegion(region: Region): Region {
  if (!region) return null;
  const [x0, y0, x1, y1] = region.bbox as [number, number, number, number];
  const valid = x0 >= 0 && y0 >= 0 && x1 <= 1 && y1 <= 1 && x0 < x1 && y0 < y1;
  if (!valid || (x1 - x0) * (y1 - y0) < MIN_BOX_AREA) return null;
  return { space: region.space, bbox: [x0, y0, x1, y1] };
}

export function iou(a: readonly number[], b: readonly number[]): number {
  const ix = Math.max(0, Math.min(a[2]!, b[2]!) - Math.max(a[0]!, b[0]!));
  const iy = Math.max(0, Math.min(a[3]!, b[3]!) - Math.max(a[1]!, b[1]!));
  const inter = ix * iy;
  const area = (r: readonly number[]) => (r[2]! - r[0]!) * (r[3]! - r[1]!);
  const union = area(a) + area(b) - inter;
  return union > 0 ? inter / union : 0;
}

const HUMAN_ONLY = new Set<string>(HUMAN_ONLY_ATTRIBUTES);

/** Drops human-only and non-applicable attributes; out-of-range step counts become null. */
export function cleanAttributes(
  featureType: FeatureType,
  attributes: CanonicalObservation['attributes'],
): CanonicalObservation['attributes'] {
  const allowed = new Set(FEATURE_ATTRIBUTE_KEYS[featureType].filter((k) => !HUMAN_ONLY.has(k)));
  const out: Record<string, unknown> = {};
  for (const [k, v] of Object.entries(attributes)) {
    if (!allowed.has(k) || v === undefined) continue;
    out[k] = v;
  }
  const steps = out.visibleStepCount;
  if (typeof steps === 'number' && (!Number.isInteger(steps) || steps < 1 || steps > 60)) out.visibleStepCount = null;
  return out as CanonicalObservation['attributes'];
}

/** Applies every post-rule; returns a new object. */
export function postProcess(canonical: KeyframeAnalysisV1): KeyframeAnalysisV1 {
  const kept: CanonicalObservation[] = [];
  for (const o of canonical.observations) {
    const cleaned: CanonicalObservation = {
      ...o,
      regionHint: cleanRegion(o.regionHint),
      attributes: cleanAttributes(o.featureType, o.attributes),
      limitations: [...new Set(o.limitations)],
    };
    const dup = cleaned.regionHint
      ? kept.find(
          (k) => k.featureType === cleaned.featureType && k.regionHint && iou(k.regionHint.bbox, cleaned.regionHint!.bbox) > DUPLICATE_IOU,
        )
      : undefined;
    if (dup) {
      dup.limitations = [...new Set([...dup.limitations, ...cleaned.limitations])].slice(0, 6);
      continue;
    }
    kept.push(cleaned);
  }
  return { ...canonical, observations: kept };
}
