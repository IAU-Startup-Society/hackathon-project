import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import {
  GuestSession,
  KeyframeAnalysisResponse,
  KeyframeAnalysisV1,
  ListPlacesQuery,
  PlaceDetail,
  PlaceList,
  PROBLEM_CODE_INFO,
  PROBLEM_CODES,
  ProblemDetails,
  parseBbox,
} from '../src/index.js';
import { buildOpenApiDocument } from '../src/openapi.js';

const read = (p: string) => JSON.parse(readFileSync(new URL(p, import.meta.url), 'utf8'));

describe('openapi.json', () => {
  it('is 3.0.3 and up to date with the zod schemas', () => {
    const committed = readFileSync(new URL('../openapi.json', import.meta.url), 'utf8');
    expect(committed).toBe(`${JSON.stringify(buildOpenApiDocument(), null, 2)}\n`);
    expect(JSON.parse(committed).openapi).toBe('3.0.3');
  });

  it('has no nullable component schemas (nullable usages are inline)', () => {
    const doc = buildOpenApiDocument();
    const nullable = Object.entries(doc.components?.schemas ?? {}).filter(([, s]) => (s as { nullable?: boolean }).nullable);
    expect(nullable.map(([n]) => n)).toEqual([]);
  });
});

describe('bbox', () => {
  it('parses longitude first', () => {
    expect(parseBbox('28.97,41.00,29.01,41.03')).toEqual({
      ok: true,
      bbox: { minLon: 28.97, minLat: 41.0, maxLon: 29.01, maxLat: 41.03 },
    });
  });
  it('rejects swapped lat/lon order that puts latitude out of range', () => {
    expect(parseBbox('41.00,28.97,41.03,190').ok).toBe(false);
  });
  it('rejects antimeridian-crossing and inverted boxes', () => {
    expect(parseBbox('179,0,-179,1').ok).toBe(false);
    expect(parseBbox('0,2,1,1').ok).toBe(false);
  });
  it('validates the query object and coerces limit', () => {
    expect(ListPlacesQuery.parse({ bbox: '28.97,41,29.01,41.03', limit: '50' }).limit).toBe(50);
    expect(ListPlacesQuery.safeParse({ bbox: '28.97;41' }).success).toBe(false);
    expect(ListPlacesQuery.safeParse({ bbox: '28.97,41,29.01,41.03', limit: '0' }).success).toBe(false);
  });
});

describe('analysis contract v0', () => {
  it('accepts the example response and canonical fixture', () => {
    const res = KeyframeAnalysisResponse.parse(read('../examples/keyframe-analysis-response.fixture.json'));
    expect(res.isFixture).toBe(true);
    KeyframeAnalysisV1.parse(read('../examples/keyframe-analysis-canonical.fixture.json'));
  });
  it('canonical schema rejects measurements and unknown keys', () => {
    const base = read('../examples/keyframe-analysis-canonical.fixture.json');
    base.observations[0].attributes.widthCm = 90;
    expect(KeyframeAnalysisV1.safeParse(base).success).toBe(false);
  });
  it('canonical schema rejects manual-only feature types and out-of-range values', () => {
    const base = read('../examples/keyframe-analysis-canonical.fixture.json');
    base.observations[0].featureType = 'route_check';
    expect(KeyframeAnalysisV1.safeParse(base).success).toBe(false);
    const b2 = read('../examples/keyframe-analysis-canonical.fixture.json');
    b2.observations[0].attributes.visibleStepCount = 61;
    expect(KeyframeAnalysisV1.safeParse(b2).success).toBe(false);
    const b3 = read('../examples/keyframe-analysis-canonical.fixture.json');
    b3.observations[0].regionHint.bbox = [0, 0, 1];
    expect(KeyframeAnalysisV1.safeParse(b3).success).toBe(false);
  });
});

describe('places, auth and problems', () => {
  const place = {
    id: '0193f1c2-7a10-7000-8000-0000000000a1',
    name: 'Fixture Hall',
    category: 'education',
    location: { lat: 41.0, lon: 29.0 },
    evidence: { publishedObservations: 0, checkpointsWithEvidence: 0, lastObservedAt: null },
    hasTour: false,
    isFixture: true,
  };
  it('accepts a place list and detail', () => {
    PlaceList.parse({ items: [place], truncated: false });
    PlaceDetail.parse({
      ...place,
      location: { lat: 41.0, lon: 29.0, accuracyM: null, source: 'manual' },
      addressText: null,
      status: 'active',
      floors: [{ id: '0193f1c2-7a10-7000-8000-0000000000b1', levelIndex: 0, label: 'Zemin kat' }],
      checkpoints: [
        {
          id: '0193f1c2-7a10-7000-8000-0000000000c1',
          placeId: place.id,
          type: 'entrance',
          name: 'Main entrance',
          floorId: '0193f1c2-7a10-7000-8000-0000000000b1',
          isPrimaryEntrance: true,
          onMainRoute: true,
          location: null,
          locationAccuracyM: null,
          status: 'active',
          isFixture: true,
        },
      ],
      lastUpdatedAt: '2026-11-27T12:00:00.000Z',
    });
  });
  it('requires isFixture on places', () => {
    const { isFixture: _omit, ...rest } = place;
    expect(PlaceList.safeParse({ items: [rest], truncated: false }).success).toBe(false);
  });
  it('accepts a guest session with millisecond timestamps', () => {
    GuestSession.parse({
      accessToken: 'a',
      accessTokenExpiresAt: '2026-11-27T12:15:00.000Z',
      refreshToken: 'r',
      refreshTokenExpiresAt: '2026-12-27T12:00:00.000Z',
      user: { id: '0193f1c2-7a10-7000-8000-0000000000d1', kind: 'guest', role: 'viewer', displayHandle: null },
    });
  });
  it('has HTTP info for every problem code', () => {
    expect(Object.keys(PROBLEM_CODE_INFO).sort()).toEqual([...PROBLEM_CODES].sort());
    ProblemDetails.parse({
      type: 'urn:accesslens:problem:not_found',
      title: 'Not found',
      status: 404,
      code: 'not_found',
      retryable: false,
      requestId: 'x',
    });
  });
});
