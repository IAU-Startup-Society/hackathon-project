import { defineConfig } from 'drizzle-kit';

// `drizzle-kit generate` works offline from the schema; migrations are applied by
// `pnpm db:migrate` (src/scripts/migrate.ts), not by drizzle-kit, so no URL is needed here.
export default defineConfig({
  dialect: 'postgresql',
  schema: './src/db/schema.ts',
  out: './drizzle',
  casing: 'snake_case',
  strict: true,
});
