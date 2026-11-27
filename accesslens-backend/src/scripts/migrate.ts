import { createPool, runMigrations } from '../db/database.js';
import { scriptEnv } from './script-env.js';

const env = scriptEnv();
const pool = createPool(env.DATABASE_URL);
try {
  await runMigrations(pool);
  process.stdout.write('Migrations applied.\n');
} finally {
  await pool.end();
}
