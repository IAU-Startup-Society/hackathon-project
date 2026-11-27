import { z } from 'zod';

/** Minimal env for CLI scripts (they do not need the API's JWT secret etc.). */
export function scriptEnv(): { DATABASE_URL: string; APP_ENV: string } {
  const parsed = z
    .object({
      DATABASE_URL: z.string().regex(/^postgres(ql)?:\/\//, 'must be a postgres:// URL'),
      APP_ENV: z.enum(['development', 'test', 'demo', 'production']).default('development'),
    })
    .safeParse({
      DATABASE_URL: process.env.DATABASE_URL || undefined,
      APP_ENV: process.env.APP_ENV || undefined,
    });
  if (!parsed.success) {
    const names = parsed.error.issues.map((i) => `  - ${i.path.join('.')}: ${i.message}`).join('\n');
    process.stderr.write(`Invalid configuration:\n${names}\n`);
    process.exit(1);
  }
  return parsed.data;
}
