/**
 * Live fixture output (AI_PROVIDER=fixture, never in production): a *synthetic*, provider-shaped answer so the
 * simulator and tests exercise the live path without a key. Responses carry `provider: "fixture"`,
 * `isFixture: true`; the app labels them "Demo result". It echoes the client's first local detection as a chair
 * in the walkway (to exercise track fusion) and adds one unlocalised staircase.
 */
import type { LiveFrameMeta } from '@accesslens/contracts';

export const LIVE_FIXTURE_MODEL = 'fixture-live-v0';

export function liveFixtureOutput(meta: Pick<LiveFrameMeta, 'localDetections'>): unknown {
  const first = meta.localDetections?.[0];
  const toGemini = (b: number[]) => [b[1]!, b[0]!, b[3]!, b[2]!].map((n) => Math.round(n * 1000));
  return {
    sceneQuality: 'good',
    sceneTextLooksLikeInstructions: false,
    observations: [
      {
        trackRef: first?.trackRef ?? null,
        category: 'chair',
        kind: 'temporary_object',
        visibility: 'observed',
        box_2d: first ? toGemini(first.box) : [450, 380, 880, 620],
        pathRelation: 'in_walkway',
        impact: 'may_block_passage',
        uncertainty: ['scale_not_determinable'],
      },
      {
        trackRef: null,
        category: 'stairs',
        kind: 'structural',
        visibility: 'partially_observed',
        box_2d: null,
        pathRelation: 'unclear',
        impact: 'level_change',
        uncertainty: ['partially_out_of_frame'],
      },
    ],
  };
}
