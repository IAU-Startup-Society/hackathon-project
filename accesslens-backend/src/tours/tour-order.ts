/**
 * Deterministic reading order for the text tour and VoiceOver (07 §4.9): the same tour always reads
 * the same way. Image anchors: top-to-bottom, then left-to-right, in bands of 5 % of the image
 * height (so two hotspots at nearly the same height read left to right). Spherical anchors: left to
 * right by yaw, then top to bottom. Ties break by id.
 */
import type { TourAnchor } from '@accesslens/contracts';

const BAND = 0.05;

function key(a: TourAnchor): [number, number] {
  return a.kind === 'image' ? [Math.floor(a.y / BAND), a.x] : [a.yawDeg, -a.pitchDeg];
}

export function compareAnchors(a: { id: string; anchor: TourAnchor }, b: { id: string; anchor: TourAnchor }): number {
  const [a1, a2] = key(a.anchor);
  const [b1, b2] = key(b.anchor);
  return a1 - b1 || a2 - b2 || (a.id < b.id ? -1 : a.id > b.id ? 1 : 0);
}

export function inReadingOrder<T extends { id: string; anchor: TourAnchor }>(items: readonly T[]): T[] {
  return [...items].sort(compareAnchors);
}
