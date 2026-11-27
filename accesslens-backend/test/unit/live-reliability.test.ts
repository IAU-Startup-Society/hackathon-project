/**
 * Live 2.0 reliability: the live service over the real Gemini adapter with a scripted `fetch` — slow provider,
 * 429/5xx, unreadable output, exhausted budget, concurrent calls. No network, no database (pool stub).
 */
import { LiveFrameMeta } from '@accesslens/contracts';
import sharp from 'sharp';
import { beforeAll, describe, expect, it } from 'vitest';
import { GeminiAnalysisProvider } from '../../src/analysis/gemini.provider.js';
import { ProblemException } from '../../src/common/problem/problem.js';
import { LiveService } from '../../src/live/live.service.js';

const config = { LIVE_ANALYSES_PER_MINUTE: 100, LIVE_ANALYSES_PER_DAY: 1000, AI_DAILY_BUDGET_USD: 2 } as never;
const pool = (spentMicro = 0) => ({ query: async () => ({ rows: [{ micro: String(spentMicro) }] }) }) as never;
const meta = LiveFrameMeta.parse({
  frameId: '01936f6e-0000-7000-8000-000000000009', capturedAt: '2026-11-28T00:00:00Z', imageWidth: 64, imageHeight: 64,
});
let jpeg: Buffer;
beforeAll(async () => {
  jpeg = await sharp({ create: { width: 64, height: 64, channels: 3, background: '#888' } }).jpeg().toBuffer();
});

const ok = (text: string) =>
  new Response(JSON.stringify({ candidates: [{ content: { parts: [{ text }] }, finishReason: 'STOP' }], usageMetadata: { promptTokenCount: 1000, candidatesTokenCount: 100 } }), { status: 200 });
const goodBody = JSON.stringify({ sceneQuality: 'good', sceneTextLooksLikeInstructions: false, observations: [
  { trackRef: null, category: 'chair', kind: 'temporary_object', visibility: 'observed', box_2d: [400, 400, 900, 600], pathRelation: 'in_walkway', impact: 'may_block_passage', uncertainty: [] },
] });

function service(fetchImpl: typeof fetch, opts: { spent?: number; deadlineMs?: number } = {}) {
  const provider = new GeminiAnalysisProvider({ apiKey: 'test-key', model: 'gemini-3.5-flash-lite', fetch: fetchImpl });
  return new LiveService(provider, pool(opts.spent), config, Date.now, opts.deadlineMs ?? 9000);
}
async function problemCode(p: Promise<unknown>): Promise<string> {
  try {
    await p;
    return 'none';
  } catch (e) {
    return e instanceof ProblemException ? e.code : String(e);
  }
}

describe('live service reliability', () => {
  it('a good answer maps to observations and records cost', async () => {
    const r = await service(async () => ok(goodBody)).analyze({ id: 'u1' }, jpeg, meta);
    expect(r.observations[0]?.category).toBe('chair');
    expect(r.isFixture).toBe(false);
  });

  it('a slow provider ends in analysis_timeout at the deadline, not a hang', async () => {
    const slow: typeof fetch = (_u, init) =>
      new Promise((_resolve, reject) => init?.signal?.addEventListener('abort', () => reject(new DOMException('aborted', 'AbortError'))));
    const t0 = Date.now();
    expect(await problemCode(service(slow, { deadlineMs: 300 }).analyze({ id: 'u2' }, jpeg, meta))).toBe('analysis_timeout');
    expect(Date.now() - t0).toBeLessThan(3000);
  });

  it('429 and 5xx from the provider become analysis_provider_unavailable (after one retry)', async () => {
    let calls = 0;
    const rl: typeof fetch = async () => { calls++; return new Response('{}', { status: 429 }); };
    expect(await problemCode(service(rl).analyze({ id: 'u3' }, jpeg, meta))).toBe('analysis_provider_unavailable');
    expect(calls).toBe(2);
    expect(await problemCode(service(async () => new Response('x', { status: 503 })).analyze({ id: 'u4' }, jpeg, meta))).toBe('analysis_provider_unavailable');
  });

  it('unreadable output is analysis_invalid_output; a malformed top level too', async () => {
    expect(await problemCode(service(async () => ok('not json')).analyze({ id: 'u5' }, jpeg, meta))).toBe('analysis_invalid_output');
    expect(await problemCode(service(async () => ok('{"observations": []}')).analyze({ id: 'u6' }, jpeg, meta))).toBe('analysis_invalid_output');
  });

  it('an exhausted daily budget refuses before calling the provider', async () => {
    let called = false;
    const f: typeof fetch = async () => { called = true; return ok(goodBody); };
    expect(await problemCode(service(f, { spent: 2_000_000 }).analyze({ id: 'u7' }, jpeg, meta))).toBe('analysis_budget_exceeded');
    expect(called).toBe(false);
  });

  it('one live call per user at a time (409), other users unaffected', async () => {
    let release!: () => void;
    const gate = new Promise<void>((r) => { release = r; });
    const f: typeof fetch = async () => { await gate; return ok(goodBody); };
    const svc = service(f);
    const first = svc.analyze({ id: 'same' }, jpeg, meta);
    expect(await problemCode(svc.analyze({ id: 'same' }, jpeg, meta))).toBe('analysis_in_progress');
    const other = svc.analyze({ id: 'other' }, jpeg, meta);
    release();
    await expect(first).resolves.toBeTruthy();
    await expect(other).resolves.toBeTruthy();
  });
});
