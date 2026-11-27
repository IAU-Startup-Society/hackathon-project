/**
 * Writes packages/contracts/openapi.json (deterministic, 2-space JSON + trailing newline).
 * `--check` exits 1 if the committed file is out of date (07 §7 step 5).
 */
import { readFileSync, writeFileSync, existsSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { buildOpenApiDocument } from '../src/openapi.js';

const out = resolve(dirname(fileURLToPath(import.meta.url)), '..', 'openapi.json');
const text = `${JSON.stringify(buildOpenApiDocument(), null, 2)}\n`;

if (process.argv.includes('--check')) {
  const current = existsSync(out) ? readFileSync(out, 'utf8') : '';
  if (current !== text) {
    console.error('openapi.json is out of date — run `pnpm --filter @accesslens/contracts export:openapi` and commit it.');
    process.exit(1);
  }
  console.log('openapi.json is up to date.');
} else {
  writeFileSync(out, text);
  console.log(`wrote ${out}`);
}
