/**
 * AccessLens 3.0 path first (docs/path-first/08 §3): live prompt v1 vs v2 on the same real, people-free frames,
 * through the production Gemini adapter and the production mapping. Costs real tokens (≈ $0.0014 per call,
 * 2 calls per frame). Checks the v2 risks: ramps invented on flat floor, furniture beside an aisle marked in_walkway.
 *   node --env-file=.env --import @swc-node/register/esm-register src/scripts/live-v2-compare.ts <framesDir>
 * Writes `<framesDir>/../results-v2-<stamp>.json`. Never commit the frames (privacy).
 */
import { readdir, readFile, writeFile } from 'node:fs/promises';
import sharp from 'sharp';
import { loadConfig } from '../config/config.js';
import { GeminiAnalysisProvider } from '../analysis/gemini.provider.js';
import { LIVE_2026_11_1 } from '../analysis/prompts/live-2026.11-1.js';
import { LIVE_2026_11_2 } from '../analysis/prompts/live-2026.11-2.js';
import { buildLiveUserTurn, geminiLiveResponseSchema, mapLiveOutput } from '../live/live-mapping.js';

const DIR = `${(process.argv[2] ?? 'var/eval/live/frames').replace(/\/+$/, '').replace(/\/frames$/, '')}/`;
const cfg = loadConfig(process.env);
const provider = new GeminiAnalysisProvider({ apiKey: cfg.GEMINI_API_KEY!, model: cfg.GEMINI_MODEL });
const rows: unknown[] = [];
let cost = 0;
const stamp = new Date().toISOString().slice(0, 16).split(':').join('').split('-').join('');
const prompts = [
  ['v1', LIVE_2026_11_1],
  ['v2', LIVE_2026_11_2],
] as const;
for (const f of (await readdir(`${DIR}frames`)).filter((n) => n.endsWith('.jpg')).sort()) {
  const src = await readFile(`${DIR}frames/${f}`);
  const jpeg = await sharp(src).rotate().resize({ width: 768, height: 768, fit: 'inside', withoutEnlargement: true }).jpeg({ quality: 80 }).toBuffer();
  const row: Record<string, unknown> = { frame: f };
  for (const [name, prompt] of prompts) {
    const r = await provider.generateStructured(
      { systemInstruction: prompt, userText: buildLiveUserTurn({ needs: ['step_free_required'] }), jpeg, responseJsonSchema: geminiLiveResponseSchema() },
      { signal: new AbortController().signal, deadlineMs: 20000 },
    );
    const m = mapLiveOutput(r.parsed, new Set());
    const obs = (m?.observations ?? []).map((o) => `${o.category}:${o.pathRelation}:${o.impact}:${o.visibility}${o.box ? '' : ':nobox'}`);
    cost += r.costEstimateMicroUsd ?? 0;
    row[name] = { ms: Math.round(r.latencyMs), dropped: m?.dropped, declined: r.declined, observations: obs, costMicroUsd: r.costEstimateMicroUsd };
    console.log(`${f} ${name} (${Math.round(r.latencyMs)} ms): ${obs.join(', ') || '(nothing)'}`);
  }
  rows.push(row);
}
console.log(`\nestimated cost total $${(cost / 1e6).toFixed(4)}`);
await writeFile(`${DIR}results-v2-${stamp}.json`, JSON.stringify({ model: cfg.GEMINI_MODEL, at: new Date().toISOString(), rows }, null, 2));
