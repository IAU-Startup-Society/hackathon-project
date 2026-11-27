/**
 * Live 2.0 audit (docs/live-2/00 §3): old keyframe prompt vs the live prompt on the same real, people-free frames,
 * through the production Gemini adapter. Costs real tokens (≈ $0.0014 per call, 2 calls per frame).
 *   node --env-file=.env --import @swc-node/register/esm-register src/scripts/live-prompt-compare.ts <framesDir>
 * Writes `<framesDir>/../results-<stamp>.json`. Never commit the frames (people, privacy).
 */
import { readdir, readFile, writeFile } from 'node:fs/promises';
import sharp from 'sharp';
import { ANALYSIS_PROMPT_VERSION } from '@accesslens/contracts';
import { loadConfig } from '../config/config.js';
import { GeminiAnalysisProvider } from '../analysis/gemini.provider.js';
import { postProcess } from '../analysis/post-process.js';
import { LIVE_2026_11_1 } from '../analysis/prompts/live-2026.11-1.js';
import { buildLiveUserTurn, geminiLiveResponseSchema, mapLiveOutput } from '../live/live-mapping.js';

const DIR = `${(process.argv[2] ?? 'var/eval/live/frames').replace(/\/+$/, '').replace(/\/frames$/, '')}/`;
const cfg = loadConfig(process.env);
const p = new GeminiAnalysisProvider({ apiKey: cfg.GEMINI_API_KEY!, model: cfg.GEMINI_MODEL });
const rows: unknown[] = [];
let cost = 0;
const stamp = new Date().toISOString().slice(0, 16).split(':').join('').split('-').join('');
for (const f of (await readdir(`${DIR}frames`)).filter((n) => n.endsWith('.jpg')).sort()) {
  const src = await readFile(`${DIR}frames/${f}`);
  const kf = await sharp(src).rotate().resize({ width: 1920, height: 1920, fit: 'inside', withoutEnlargement: true }).jpeg({ quality: 82 }).toBuffer({ resolveWithObject: true });
  const lv = await sharp(src).rotate().resize({ width: 1024, height: 1024, fit: 'inside', withoutEnlargement: true }).jpeg({ quality: 80 }).toBuffer();
  const ac = new AbortController();
  const old = await p.analyze(
    { jpeg: kf.data, width: kf.info.width, height: kf.info.height, promptVersion: ANALYSIS_PROMPT_VERSION },
    { signal: ac.signal, deadlineMs: 20000 },
  );
  const oldObs = postProcess(old.canonical as never).observations.map(
    (o) => `${o.featureType}${o.featureType === 'obstruction' ? '/' + String((o.attributes as { kind?: string }).kind) : ''}`,
  );
  const live = await p.generateStructured(
    { systemInstruction: LIVE_2026_11_1, userText: buildLiveUserTurn({}), jpeg: lv, responseJsonSchema: geminiLiveResponseSchema() },
    { signal: ac.signal, deadlineMs: 20000 },
  );
  const m = mapLiveOutput(live.parsed, new Set());
  const newObs = (m?.observations ?? []).map((o) => `${o.category}:${o.pathRelation}:${o.impact}${o.box ? '' : ':nobox'}`);
  cost += (old.costEstimateMicroUsd ?? 0) + (live.costEstimateMicroUsd ?? 0);
  rows.push({
    frame: f,
    old: { ms: Math.round(old.latencyMs), observations: oldObs },
    live: { ms: Math.round(live.latencyMs), dropped: m?.dropped, declined: live.declined, observations: newObs, usage: live.usage, costMicroUsd: live.costEstimateMicroUsd },
  });
  console.log(`\n${f}\n  OLD kf-2026.11-1 (${Math.round(old.latencyMs)} ms): ${oldObs.join(', ') || '(nothing)'}`);
  console.log(`  NEW live-2026.11-1 (${Math.round(live.latencyMs)} ms, dropped ${m?.dropped}): ${newObs.join(', ') || '(nothing)'}`);
}
console.log(`\nestimated cost total $${(cost / 1e6).toFixed(4)}`);
await writeFile(`${DIR}results-${stamp}.json`, JSON.stringify({ model: cfg.GEMINI_MODEL, at: new Date().toISOString(), rows }, null, 2));
