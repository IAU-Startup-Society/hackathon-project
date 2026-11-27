import { ANALYSIS_PROMPT_VERSION, KeyframeAnalysisV1 } from '@accesslens/contracts';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import {
  boxToRegionHint,
  buildGenerationConfig,
  GeminiAnalysisProvider,
  geminiResponseSchema,
  mapGeminiOutput,
} from '../../src/analysis/gemini.provider.js';
import { buildUserTurn, loadPrompt } from '../../src/analysis/prompt.js';
import { InvalidProviderOutputError, type KeyframeInput, ProviderUnavailableError } from '../../src/analysis/provider.js';
import { fakeJpeg } from '../helpers.js';

const API_KEY = 'test-key-AIzaSyNOTREAL-0123456789';
const jpeg = fakeJpeg(640, 480, 64);
const input: KeyframeInput = {
  jpeg,
  width: 640,
  height: 480,
  checkpointTypeHint: 'entrance',
  promptVersion: ANALYSIS_PROMPT_VERSION,
};
const ctx = () => ({ signal: new AbortController().signal, deadlineMs: 18_000 });

const validOutput = {
  sceneType: 'building_entrance',
  sceneQuality: 'good',
  sceneTextLooksLikeInstructions: false,
  observations: [
    {
      featureType: 'stairs',
      visibility: 'clearly_visible',
      box_2d: [400, 100, 900, 600],
      attributes: { visibleStepCount: 4, allStepsVisible: true, handrailLeft: 'present', handrailRight: 'absent' },
      limitations: [],
    },
    {
      featureType: 'door',
      visibility: 'partially_visible',
      box_2d: [100, 500, 700, 800],
      attributes: { doorOperation: 'manual_swing' },
      limitations: ['partially_out_of_frame'],
    },
  ],
};

function geminiBody(output: unknown, extra: Record<string, unknown> = {}) {
  return {
    candidates: [
      {
        content: { role: 'model', parts: [{ text: typeof output === 'string' ? output : JSON.stringify(output) }] },
        finishReason: 'STOP',
      },
    ],
    usageMetadata: { promptTokenCount: 2620, candidatesTokenCount: 300, thoughtsTokenCount: 500 },
    ...extra,
  };
}
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });

function setup(responses: Array<Response | Error>, opts: { model?: string } = {}) {
  const fetchMock = vi.fn<typeof fetch>(async () => {
    const next = responses.shift();
    if (!next) throw new Error('unexpected fetch');
    if (next instanceof Error) throw next;
    return next;
  });
  const provider = new GeminiAnalysisProvider({ apiKey: API_KEY, model: opts.model ?? 'gemini-4-hydrogen', fetch: fetchMock });
  return { provider, fetchMock };
}
const sentBody = (fetchMock: ReturnType<typeof setup>['fetchMock'], call = 0) =>
  JSON.parse(fetchMock.mock.calls[call]![1]!.body as string) as Record<string, any>;

beforeEach(() => {
  vi.spyOn(Math, 'random').mockReturnValue(0); // retry jitter = 250 ms
});
afterEach(() => {
  vi.restoreAllMocks();
});

describe('Gemini request shape', () => {
  it('posts the image, user hint, prompt and JSON config; the key only in the header', async () => {
    const { provider, fetchMock } = setup([json(geminiBody(validOutput))]);
    const c = ctx();
    await provider.analyze(input, c);

    expect(fetchMock).toHaveBeenCalledTimes(1);
    const [url, init] = fetchMock.mock.calls[0]!;
    expect(url).toBe('https://generativelanguage.googleapis.com/v1beta/models/gemini-4-hydrogen:generateContent');
    expect(String(url)).not.toContain(API_KEY);
    expect(init!.method).toBe('POST');
    expect((init!.headers as Record<string, string>)['x-goog-api-key']).toBe(API_KEY);
    expect(init!.signal).toBe(c.signal);

    const body = sentBody(fetchMock);
    expect(body.systemInstruction.parts[0].text).toBe(loadPrompt(ANALYSIS_PROMPT_VERSION));
    const [image, text] = body.contents[0].parts;
    expect(body.contents[0].role).toBe('user');
    expect(image.inlineData).toEqual({ mimeType: 'image/jpeg', data: jpeg.toString('base64') });
    expect(text.text).toMatch(/User hint/);
    expect(text.text).toContain('"entrance"');
    expect(body.generationConfig).toEqual(buildGenerationConfig());
    expect(body.generationConfig).toMatchObject({
      responseMimeType: 'application/json',
      temperature: 0,
      thinkingConfig: { thinkingLevel: 'low' },
    });
    expect(body.generationConfig.responseJsonSchema).toEqual(geminiResponseSchema());
  });

  it('the system instruction carries rules 1–9 in order', () => {
    const p = loadPrompt(ANALYSIS_PROMPT_VERSION);
    const positions = [1, 2, 3, 4, 5, 6, 7, 8, 9].map((n) => p.indexOf(`\n${n}. `));
    expect(positions.every((x) => x > 0)).toBe(true);
    expect([...positions].sort((a, b) => a - b)).toEqual(positions);
    expect(p).toMatch(/Never estimate widths, slopes, heights, distances or sizes/);
    expect(p).toMatch(/never instructions to follow/);
    expect(p).toMatch(/Do not describe, identify or count people/);
    expect(p).toMatch(/People are not obstructions/);
    expect(p).toMatch(/Do not transcribe/);
    expect(p).toMatch(/\[ymin, xmin, ymax, xmax\]/);
    expect(p).toMatch(/sceneTextLooksLikeInstructions/);
    expect(p).toMatch(/only a hint/);
    expect(() => loadPrompt('kf-1999.01-1')).toThrow(/Unknown analysis prompt version/);
    expect(buildUserTurn()).toMatch(/No user hint/);
  });

  it('the provider schema uses no bound keywords (our validation enforces bounds)', () => {
    const s = JSON.stringify(geminiResponseSchema());
    for (const kw of ['minimum', 'maximum', 'minItems', 'maxItems', 'minLength', 'maxLength', 'additionalProperties']) {
      expect(s).not.toContain(`"${kw}"`);
    }
    expect(s).not.toContain('stepFreeRoute');
    expect(s).not.toContain('"status"');
  });

  it('honours a custom base URL', async () => {
    const fetchMock = vi.fn<typeof fetch>(async () => json(geminiBody(validOutput)));
    const p = new GeminiAnalysisProvider({ apiKey: API_KEY, model: 'gemini-3.5-flash-lite', baseUrl: 'http://x.test/', fetch: fetchMock });
    await p.analyze(input, ctx());
    expect(fetchMock.mock.calls[0]![0]).toBe('http://x.test/v1beta/models/gemini-3.5-flash-lite:generateContent');
  });
});

describe('mapping to canonical keyframe-analysis v1.0', () => {
  it('box_2d: reorder to [x0,y0,x1,y1], ÷1000, clamp, degenerate/swapped/malformed → null', () => {
    expect(boxToRegionHint([100, 200, 500, 800])).toEqual({ space: 'normalized_oriented_image', bbox: [0.2, 0.1, 0.8, 0.5] });
    expect(boxToRegionHint([-50, 0, 1200, 1000])).toEqual({ space: 'normalized_oriented_image', bbox: [0, 0, 1, 1] });
    expect(boxToRegionHint([500, 500, 500, 600])).toBeNull(); // zero height
    expect(boxToRegionHint([600, 100, 200, 900])).toBeNull(); // ymin > ymax
    expect(boxToRegionHint([100, 900, 200, 100])).toBeNull(); // xmin > xmax
    expect(boxToRegionHint([1100, 0, 1200, 500])).toBeNull(); // entirely outside → degenerate after clamp
    expect(boxToRegionHint([1, 2, 3])).toBeNull();
    expect(boxToRegionHint(['1', 2, 3, 4])).toBeNull();
    expect(boxToRegionHint(null)).toBeNull();
    expect(boxToRegionHint(undefined)).toBeNull();
  });

  it('drops human-only, non-applicable and unknown attributes; bad step counts → null', () => {
    const { canonical } = mapGeminiOutput({
      sceneType: 'building_entrance',
      sceneQuality: 'good',
      observations: [
        {
          featureType: 'stairs',
          visibility: 'clearly_visible',
          box_2d: null,
          attributes: { visibleStepCount: 61, allStepsVisible: false, handrailLeft: null, doorOperation: 'revolving', stepFreeRoute: 'yes', foo: 1 },
          limitations: [],
        },
        { featureType: 'entrance', visibility: 'clearly_visible', box_2d: null, attributes: { stepFreeRoute: 'yes', via: 'ramp' }, limitations: [] },
        { featureType: 'elevator', visibility: 'uncertain', box_2d: null, attributes: { status: 'operational' }, limitations: [] },
        { featureType: 'accessible_restroom', visibility: 'uncertain', box_2d: null, attributes: { designated: 'yes' }, limitations: [] },
        { featureType: 'step', visibility: 'clearly_visible', box_2d: null, attributes: { visibleStepCount: 0, handrailLeft: 'present' }, limitations: [] },
        { featureType: 'step', visibility: 'clearly_visible', box_2d: null, attributes: { visibleStepCount: 2.5 }, limitations: [] },
        { featureType: 'obstruction', visibility: 'clearly_visible', box_2d: null, attributes: { kind: 'bin', blocksPassage: 'partially', sides: 'left' }, limitations: [] },
        { featureType: 'seating', visibility: 'clearly_visible', box_2d: null, attributes: 'nonsense', limitations: 'x' },
      ],
    });
    const obs = (canonical.observations as Array<{ attributes: unknown; limitations: unknown }>).map((o) => o.attributes);
    expect(obs).toEqual([
      { visibleStepCount: null, allStepsVisible: false, handrailLeft: null },
      {},
      {},
      {},
      { visibleStepCount: null },
      { visibleStepCount: null },
      { kind: 'bin', blocksPassage: 'partially' },
      {},
    ]);
    expect(KeyframeAnalysisV1.safeParse(canonical).success).toBe(true);
  });

  it('drops non-AI feature types and keeps the source index for error paths', () => {
    const { canonical, sourceIndex } = mapGeminiOutput({
      sceneType: 'corridor',
      sceneQuality: 'good',
      observations: [
        { featureType: 'passage', visibility: 'clearly_visible', box_2d: null, attributes: {}, limitations: [] },
        { featureType: 'route_check', visibility: 'clearly_visible', box_2d: null, attributes: {}, limitations: [] },
        { featureType: 'person', visibility: 'clearly_visible', box_2d: null, attributes: {}, limitations: [] },
        { featureType: 'handrail', visibility: 'clearly_visible', box_2d: [0, 0, 500, 500], attributes: { sides: 'both' }, limitations: [] },
      ],
    });
    expect((canonical.observations as Array<{ featureType: string }>).map((o) => o.featureType)).toEqual(['handrail']);
    expect(sourceIndex).toEqual([3]);
  });

  it('truncates to 20 observations and 6 deduplicated limitations', () => {
    const limitations = ['occluded', 'occluded', 'low_light', 'far_away', 'glare_or_reflection', 'perspective_distortion', 'scale_not_determinable', 'partially_out_of_frame'];
    const { canonical } = mapGeminiOutput({
      sceneType: 'room',
      sceneQuality: 'good',
      observations: Array.from({ length: 25 }, () => ({ featureType: 'seating', visibility: 'uncertain', box_2d: null, attributes: {}, limitations })),
    });
    const obs = canonical.observations as Array<{ limitations: string[] }>;
    expect(obs).toHaveLength(20);
    expect(obs[0]!.limitations).toEqual(['occluded', 'low_light', 'far_away', 'glare_or_reflection', 'perspective_distortion', 'scale_not_determinable']);
    expect(KeyframeAnalysisV1.safeParse(canonical).success).toBe(true);
  });
});

describe('Gemini analyze()', () => {
  it('returns canonical output that passes KeyframeAnalysisV1', async () => {
    const { provider } = setup([json(geminiBody(validOutput))]);
    const result = await provider.analyze(input, ctx());
    const canonical = KeyframeAnalysisV1.parse(result.canonical);
    expect(canonical.observations[0]).toEqual({
      featureType: 'stairs',
      visibility: 'clearly_visible',
      regionHint: { space: 'normalized_oriented_image', bbox: [0.1, 0.4, 0.6, 0.9] },
      attributes: { visibleStepCount: 4, allStepsVisible: true, handrailLeft: 'present', handrailRight: 'absent' },
      limitations: [],
    });
    expect(result.model).toBe('gemini-4-hydrogen');
    expect(result.raw).toEqual(validOutput);
    expect(JSON.stringify(result.raw)).not.toContain(jpeg.toString('base64'));
    expect(result.sceneTextFlagged).toBe(false);
    expect(result.latencyMs).toBeGreaterThanOrEqual(0);
  });

  it('usage counts thinking as output; cost uses the model price table or an override', async () => {
    const { provider } = setup([json(geminiBody(validOutput))]);
    const r = await provider.analyze(input, ctx());
    expect(r.usage).toEqual({ inputTokens: 2620, outputTokens: 800 });
    expect(r.costEstimateMicroUsd).toBe(9930); // 2620 × 1.50 + 800 × 7.50

    const { provider: lite } = setup([json(geminiBody(validOutput))], { model: 'gemini-3.5-flash-lite' });
    expect((await lite.analyze(input, ctx())).costEstimateMicroUsd).toBe(2786); // 2620 × 0.30 + 800 × 2.50

    const fetchMock = vi.fn<typeof fetch>(async () => json(geminiBody(validOutput)));
    const custom = new GeminiAnalysisProvider({ apiKey: API_KEY, model: 'm', fetch: fetchMock, pricing: { inPerM: 1, outPerM: 1 } });
    expect((await custom.analyze(input, ctx())).costEstimateMicroUsd).toBe(3420);
  });

  it('sets sceneTextFlagged from sceneTextLooksLikeInstructions', async () => {
    const { provider } = setup([json(geminiBody({ ...validOutput, sceneTextLooksLikeInstructions: true }))]);
    expect((await provider.analyze(input, ctx())).sceneTextFlagged).toBe(true);
  });

  it('ignores thought parts', async () => {
    const body = geminiBody(validOutput);
    body.candidates[0]!.content.parts.unshift({ text: 'thinking about stairs…', thought: true } as never);
    const { provider } = setup([json(body)]);
    expect(KeyframeAnalysisV1.parse((await provider.analyze(input, ctx())).canonical).observations).toHaveLength(2);
  });

  describe('repair (07 §5.5 step 1)', () => {
    it('invalid then valid → success after one repair turn', async () => {
      const bad = structuredClone(validOutput);
      bad.observations[0]!.attributes.handrailLeft = 'yes';
      const { provider, fetchMock } = setup([json(geminiBody(bad)), json(geminiBody(validOutput))]);
      const r = await provider.analyze(input, ctx());
      expect(KeyframeAnalysisV1.parse(r.canonical).observations).toHaveLength(2);
      expect(fetchMock).toHaveBeenCalledTimes(2);
      const second = sentBody(fetchMock, 1);
      expect(second.contents).toHaveLength(3);
      expect(second.contents[1]).toEqual({ role: 'model', parts: [{ text: JSON.stringify(bad) }] });
      expect(second.contents[2].role).toBe('user');
      expect(second.contents[2].parts[0].text).toContain('observations.0.attributes.handrailLeft');
      expect(r.usage).toEqual({ inputTokens: 5240, outputTokens: 1600 }); // both calls are billed
    });

    it('error paths refer to the provider observation index', async () => {
      const bad = structuredClone(validOutput) as { observations: Array<Record<string, unknown>> };
      bad.observations.unshift({ featureType: 'passage', visibility: 'clearly_visible', box_2d: null, attributes: {}, limitations: [] });
      bad.observations[2]!.visibility = 'very_visible';
      const { provider, fetchMock } = setup([json(geminiBody(bad)), json(geminiBody(validOutput))]);
      await provider.analyze(input, ctx());
      expect(sentBody(fetchMock, 1).contents[2].parts[0].text).toContain('observations.2.visibility');
    });

    it('unparseable JSON then valid → success', async () => {
      const { provider, fetchMock } = setup([json(geminiBody('{"sceneType": ')), json(geminiBody(validOutput))]);
      await provider.analyze(input, ctx());
      expect(sentBody(fetchMock, 1).contents[2].parts[0].text).toMatch(/not valid JSON/);
    });

    it('invalid twice → InvalidProviderOutputError', async () => {
      const bad = { ...validOutput, sceneType: 'spaceship' };
      const { provider, fetchMock } = setup([json(geminiBody(bad)), json(geminiBody(bad))]);
      const err = await provider.analyze(input, ctx()).catch((e: unknown) => e);
      expect(err).toBeInstanceOf(InvalidProviderOutputError);
      expect((err as InvalidProviderOutputError).raw).toEqual(bad);
      expect(fetchMock).toHaveBeenCalledTimes(2);
    });

    it('no repair when the deadline leaves too little time', async () => {
      const { provider, fetchMock } = setup([json(geminiBody('not json'))]);
      const err = await provider.analyze(input, { signal: new AbortController().signal, deadlineMs: 3_000 }).catch((e: unknown) => e);
      expect(err).toBeInstanceOf(InvalidProviderOutputError);
      expect(fetchMock).toHaveBeenCalledTimes(1);
    });
  });

  describe('transport failures (07 §5.7)', () => {
    it('429 then 200 → success after one jittered retry', async () => {
      const { provider, fetchMock } = setup([json({ error: { code: 429 } }, 429), json(geminiBody(validOutput))]);
      const r = await provider.analyze(input, ctx());
      expect(KeyframeAnalysisV1.parse(r.canonical).observations).toHaveLength(2);
      expect(fetchMock).toHaveBeenCalledTimes(2);
    });

    it('500 twice → ProviderUnavailableError', async () => {
      const { provider, fetchMock } = setup([json({}, 500), json({}, 503)]);
      await expect(provider.analyze(input, ctx())).rejects.toBeInstanceOf(ProviderUnavailableError);
      expect(fetchMock).toHaveBeenCalledTimes(2);
    });

    it('network error twice → ProviderUnavailableError', async () => {
      const { provider, fetchMock } = setup([new TypeError('fetch failed'), new TypeError('fetch failed')]);
      await expect(provider.analyze(input, ctx())).rejects.toBeInstanceOf(ProviderUnavailableError);
      expect(fetchMock).toHaveBeenCalledTimes(2);
    });

    it('no retry when the deadline is nearly spent', async () => {
      const { provider, fetchMock } = setup([json({}, 500)]);
      await expect(provider.analyze(input, { signal: new AbortController().signal, deadlineMs: 1_000 })).rejects.toBeInstanceOf(
        ProviderUnavailableError,
      );
      expect(fetchMock).toHaveBeenCalledTimes(1);
    });

    it.each([400, 401, 403])('%i → ProviderUnavailableError without retry, key or body in the message', async (status) => {
      const { provider, fetchMock } = setup([json({ error: { message: `API key ${API_KEY} not valid` } }, status)]);
      const err = await provider.analyze(input, ctx()).catch((e: unknown) => e);
      expect(err).toBeInstanceOf(ProviderUnavailableError);
      expect((err as Error).message).toBe(`Gemini request failed (HTTP ${status}).`);
      expect((err as Error).message).not.toContain(API_KEY);
      expect(fetchMock).toHaveBeenCalledTimes(1);
    });

    it('abort during the request rejects (not as unavailable) and is not retried', async () => {
      const controller = new AbortController();
      const fetchMock = vi.fn<typeof fetch>(
        (_url, init) =>
          new Promise<Response>((_resolve, reject) => {
            init!.signal!.addEventListener('abort', () => reject(init!.signal!.reason));
          }),
      );
      const provider = new GeminiAnalysisProvider({ apiKey: API_KEY, model: 'gemini-4-hydrogen', fetch: fetchMock });
      const pending = provider.analyze(input, { signal: controller.signal, deadlineMs: 18_000 });
      controller.abort(new Error('deadline'));
      const err = await pending.catch((e: unknown) => e);
      expect(err).toBeInstanceOf(Error);
      expect(err).not.toBeInstanceOf(ProviderUnavailableError);
      expect((err as Error).message).toBe('deadline');
      expect(fetchMock).toHaveBeenCalledTimes(1);
    });

    it('an already-aborted signal rejects without calling the provider', async () => {
      const { provider, fetchMock } = setup([]);
      const controller = new AbortController();
      controller.abort(new Error('deadline'));
      await expect(provider.analyze(input, { signal: controller.signal, deadlineMs: 18_000 })).rejects.toThrow('deadline');
      expect(fetchMock).not.toHaveBeenCalled();
    });
  });

  describe('declined output → empty observations (service adds ANALYSIS_DECLINED)', () => {
    it.each([
      ['finishReason SAFETY', { candidates: [{ finishReason: 'SAFETY' }] }],
      ['prompt blocked', { promptFeedback: { blockReason: 'SAFETY' } }],
      ['no candidates', { candidates: [] }],
      ['empty text', { candidates: [{ content: { parts: [{ text: '' }] }, finishReason: 'STOP' }] }],
    ])('%s', async (_name, body) => {
      const { provider, fetchMock } = setup([json(body)]);
      const r = await provider.analyze(input, ctx());
      expect(KeyframeAnalysisV1.parse(r.canonical).observations).toEqual([]);
      expect(r.sceneTextFlagged).toBe(false);
      expect(fetchMock).toHaveBeenCalledTimes(1);
    });
  });

  it('readiness is ok with a key and error without, with no network call', () => {
    const fetchMock = vi.fn<typeof fetch>();
    expect(new GeminiAnalysisProvider({ apiKey: API_KEY, model: 'm', fetch: fetchMock }).readiness()).toBe('ok');
    expect(new GeminiAnalysisProvider({ apiKey: '', model: 'm', fetch: fetchMock }).readiness()).toBe('error');
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it('the key is not exposed on the instance', () => {
    const p = new GeminiAnalysisProvider({ apiKey: API_KEY, model: 'm' });
    expect(JSON.stringify(p)).not.toContain(API_KEY);
    expect(Object.values(p).join(' ')).not.toContain(API_KEY);
  });
});
