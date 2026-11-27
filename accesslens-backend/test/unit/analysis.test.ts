import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, join } from 'node:path';
import { KeyframeAnalysisResponse } from '@accesslens/contracts';
import { describe, expect, it } from 'vitest';
import { AnalysisService, cleanRegion } from '../../src/analysis/analysis.service.js';
import { FixtureAnalysisProvider, NotImplementedProvider } from '../../src/analysis/fixture.provider.js';
import { isJpeg, jpegSize } from '../../src/analysis/jpeg.js';
import type { KeyframeAnalysisProvider } from '../../src/analysis/provider.js';
import { ProblemException } from '../../src/common/problem/problem.js';
import { expectContract, fakeJpeg } from '../helpers.js';

const contractsRoot = dirname(createRequire(import.meta.url).resolve('@accesslens/contracts/openapi.json'));
const exampleResponse = JSON.parse(
  readFileSync(join(contractsRoot, 'examples', 'keyframe-analysis-response.fixture.json'), 'utf8'),
);
const input = { jpeg: fakeJpeg(640, 480), width: 640, height: 480 };
const withoutIds = (r: Record<string, unknown>) => ({
  ...r,
  frameId: '-',
  analysisId: '-',
  observations: (r.observations as Record<string, unknown>[]).map((o) => ({ ...o, id: '-' })),
});

describe('fixture analysis (P01-T14)', () => {
  it('returns the frozen contract example (fresh ids), labelled as fixture', async () => {
    const res = await new AnalysisService(new FixtureAnalysisProvider()).analyze(input);
    expectContract(KeyframeAnalysisResponse, res);
    expect(res).toMatchObject({ provider: 'fixture', isFixture: true, status: 'succeeded' });
    expect(withoutIds(res)).toEqual(withoutIds(exampleResponse));
    expect(res.observations.every((o) => o.publicationState === 'private' && o.reviewState === 'suggested')).toBe(true);
  });

  it('maps invalid provider output to analysis_invalid_output', async () => {
    const bad: KeyframeAnalysisProvider = {
      id: 'fixture',
      readiness: () => 'ok',
      analyze: async () => ({ canonical: { schemaVersion: '1.0', extra: true }, raw: null, model: 'x', usage: {}, latencyMs: 1 }),
    };
    await expect(new AnalysisService(bad).analyze(input)).rejects.toMatchObject({ code: 'analysis_invalid_output' });
  });

  it('an unimplemented provider answers 503 analysis_provider_unavailable, never a fake result', async () => {
    const p = new NotImplementedProvider('gemini');
    expect(p.readiness()).toBe('error');
    const err = await new AnalysisService(p).analyze(input).catch((e: unknown) => e);
    expect(err).toBeInstanceOf(ProblemException);
    expect((err as ProblemException).code).toBe('analysis_provider_unavailable');
  });

  it('empty output carries ANALYSIS_DECLINED and the full not-seen checklist', async () => {
    const empty: KeyframeAnalysisProvider = {
      id: 'fixture',
      readiness: () => 'ok',
      analyze: async () => ({
        canonical: { schemaVersion: '1.0', sceneType: 'other', sceneQuality: 'dark', observations: [] },
        raw: null,
        model: 'x',
        usage: {},
        latencyMs: 3.6,
      }),
    };
    const res = await new AnalysisService(empty).analyze(input);
    expect(res.notices).toEqual(['ABSENCE_NOT_DETERMINABLE', 'ANALYSIS_DECLINED']);
    expect(res.notSeenInFrame).toHaveLength(8);
    expect(res.latencyMs).toBe(4);
  });
});

describe('cleanRegion (07 §5.5)', () => {
  const r = (bbox: number[]) => ({ space: 'normalized_oriented_image' as const, bbox });
  it('keeps valid boxes', () => expect(cleanRegion(r([0.1, 0.1, 0.5, 0.5]))).toEqual(r([0.1, 0.1, 0.5, 0.5])));
  it('drops inverted boxes', () => expect(cleanRegion(r([0.5, 0.1, 0.1, 0.5]))).toBeNull());
  it('drops boxes under 0.5 % of the image', () => expect(cleanRegion(r([0.1, 0.1, 0.15, 0.15]))).toBeNull());
  it('passes null through', () => expect(cleanRegion(null)).toBeNull());
});

describe('jpeg checks', () => {
  it('recognises JPEG magic and reads the SOF size', () => {
    const jpeg = fakeJpeg(1440, 1920, 1000);
    expect(isJpeg(jpeg)).toBe(true);
    expect(jpegSize(jpeg)).toEqual({ width: 1440, height: 1920 });
  });
  it('rejects other bytes', () => {
    expect(isJpeg(Buffer.from('\x89PNG\r\n\x1a\n'))).toBe(false);
    expect(jpegSize(Buffer.from([0xff, 0xd8, 0x00]))).toBeNull();
  });
});
