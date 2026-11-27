import { fileURLToPath } from 'node:url';
import { createPool } from '../db/database.js';
import { seedDatabase } from '../seed/seed.js';
import { scriptEnv } from './script-env.js';

const env = scriptEnv();
const pilotFile =
  process.env.PILOT_SEED_FILE || fileURLToPath(new URL('../../seed/pilot/pilot-place.json', import.meta.url));

const pool = createPool(env.DATABASE_URL);
try {
  await seedDatabase(pool, {
    appEnv: env.APP_ENV,
    pilotFile,
    log: (line) => process.stdout.write(`${line}\n`),
  });
  process.stdout.write('Seed complete.\n');
} finally {
  await pool.end();
}
