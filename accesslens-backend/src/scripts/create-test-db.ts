/**
 * Creates a separate integration-test database (e.g. one per parallel work session) on the
 * local server, with the extensions the migrations expect. Usage:
 *   pnpm db:create-test accesslens_test_p02
 * then run tests with TEST_DATABASE_URL pointing at that database.
 */
import { createPool } from '../db/database.js';
import { scriptEnv } from './script-env.js';

const name = process.argv[2] ?? '';
if (!/^accesslens_test_[a-z0-9]{1,20}$/.test(name)) {
  process.stderr.write('Usage: pnpm db:create-test accesslens_test_<suffix>  (suffix: a-z, 0-9)\n');
  process.exit(1);
}

const env = scriptEnv();
const admin = createPool(env.DATABASE_URL);
try {
  const exists = await admin.query('SELECT 1 FROM pg_database WHERE datname = $1', [name]);
  if (exists.rowCount === 0) {
    // Identifier is validated by the regex above; CREATE DATABASE cannot take a bind parameter.
    await admin.query(`CREATE DATABASE "${name}"`);
  }
} finally {
  await admin.end();
}

const url = new URL(env.DATABASE_URL);
url.pathname = `/${name}`;
const pool = createPool(url.toString());
try {
  for (const ext of ['postgis', 'pg_trgm', 'citext']) {
    await pool.query(`CREATE EXTENSION IF NOT EXISTS ${ext}`);
  }
  url.password = '***';
  process.stdout.write(`Test database ready: ${url.toString()}\n`);
} finally {
  await pool.end();
}
