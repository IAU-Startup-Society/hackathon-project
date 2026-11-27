import { z } from 'zod';

/**
 * Environment configuration. The process refuses to start when this does not
 * validate; error messages name the variable, never its value.
 */
const bool = z
  .enum(['true', 'false', '1', '0'])
  .transform((v) => v === 'true' || v === '1');

export const configSchema = z
  .object({
    APP_ENV: z.enum(['development', 'test', 'demo', 'production']).default('development'),
    HOST: z.string().min(1).default('127.0.0.1'),
    PORT: z.coerce.number().int().min(1).max(65535).default(3310),
    LOG_LEVEL: z.enum(['fatal', 'error', 'warn', 'info', 'debug', 'trace', 'silent']).default('info'),
    LOG_PRETTY: bool.default(false),
    TRUST_PROXY: bool.default(true),

    DATABASE_URL: z
      .string()
      .min(1)
      .refine((v) => /^postgres(ql)?:\/\//.test(v), 'must be a postgres:// or postgresql:// URL'),

    JWT_ACCESS_SECRET: z.string().min(32, 'must be at least 32 characters'),
    ACCESS_TOKEN_TTL_SECONDS: z.coerce.number().int().positive().default(900),
    REFRESH_TOKEN_TTL_DAYS: z.coerce.number().int().positive().default(30),

    RATE_LIMIT_PER_MINUTE: z.coerce.number().int().positive().default(120),

    STORAGE_DRIVER: z.enum(['local']).default('local'),
    STORAGE_LOCAL_DIR: z.string().min(1).default('./var/storage'),

    AI_PROVIDER: z.enum(['fixture', 'gemini']).default('fixture'),
    GEMINI_API_KEY: z.string().min(1).optional(),
    GEMINI_MODEL: z.string().min(1).default('gemini-4-hydrogen'),
    /** Override only for tests/proxies (e.g. an unreachable local URL so tests never call Google). */
    GEMINI_BASE_URL: z.url().optional(),

    // Analysis limits and budget (07 §3.3, P02-T05)
    ANALYSES_PER_DAY_GUEST: z.coerce.number().int().positive().default(20),
    ANALYSES_PER_DAY_CONTRIBUTOR: z.coerce.number().int().positive().default(200),
    ANALYSES_PER_MINUTE: z.coerce.number().int().positive().default(6),
    /** Global daily AI spend cap in USD (estimate from the price table, 16); 0 disables live analysis. */
    AI_DAILY_BUDGET_USD: z.coerce.number().min(0).default(2),
    // Live 2.0 stateless live-frame analysis (docs/live-2/04). Counted in memory (single process), and its
    // estimated spend counts against AI_DAILY_BUDGET_USD together with keyframe analyses.
    LIVE_ANALYSES_PER_MINUTE: z.coerce.number().int().positive().default(24),
    LIVE_ANALYSES_PER_DAY: z.coerce.number().int().positive().default(1500),
  })
  .superRefine((cfg, ctx) => {
    if (cfg.AI_PROVIDER === 'fixture' && cfg.APP_ENV === 'production') {
      ctx.addIssue({
        code: 'custom',
        path: ['AI_PROVIDER'],
        message: 'fixture is not allowed when APP_ENV=production (07 §5.6)',
      });
    }
    if (cfg.AI_PROVIDER === 'gemini' && !cfg.GEMINI_API_KEY) {
      ctx.addIssue({
        code: 'custom',
        path: ['GEMINI_API_KEY'],
        message: 'is required when AI_PROVIDER=gemini',
      });
    }
  });

export type AppConfig = z.infer<typeof configSchema>;

export class ConfigError extends Error {
  constructor(readonly problems: string[]) {
    super(`Invalid configuration:\n${problems.map((p) => `  - ${p}`).join('\n')}`);
    this.name = 'ConfigError';
  }
}

/** Validates the given environment. Throws ConfigError naming variables only. */
export function loadConfig(env: NodeJS.ProcessEnv = process.env): AppConfig {
  // Treat empty strings as unset so `FOO=` in .env behaves like a missing variable.
  const cleaned: Record<string, string> = {};
  for (const [k, v] of Object.entries(env)) {
    if (v !== undefined && v !== '') cleaned[k] = v;
  }
  const result = configSchema.safeParse(cleaned);
  if (result.success) return result.data;
  const problems = result.error.issues.map((issue) => {
    const name = issue.path.join('.') || '(root)';
    // Only the variable name and the rule; zod 4 does not include the input
    // value in issue messages unless asked to, and we never ask.
    const key = String(issue.path[0] ?? '');
    const rule = issue.code === 'invalid_type' && cleaned[key] === undefined ? 'is required' : issue.message;
    return `${name}: ${rule}`;
  });
  throw new ConfigError(problems);
}

export const APP_CONFIG = Symbol('APP_CONFIG');
