import { z } from 'zod';

// GET /v1/health — liveness only, no dependencies checked.
export const HealthResponse = z.object({
  status: z.enum(['ok']),
}).meta({ id: 'HealthResponse' });
export type HealthResponse = z.infer<typeof HealthResponse>;

export const READINESS_CHECK_STATUSES = ['ok', 'error', 'not_configured'] as const;
export const ReadinessCheckStatus = z.enum(READINESS_CHECK_STATUSES).meta({ id: 'ReadinessCheckStatus' });
export type ReadinessCheckStatus = z.infer<typeof ReadinessCheckStatus>;

// GET /v1/ready — 200 when ready, 503 with the same body when not. Never contains secret values.
export const ReadinessResponse = z.object({
  status: z.enum(['ready', 'not_ready']),
  checks: z.object({
    database: ReadinessCheckStatus,
    storage: ReadinessCheckStatus,
    aiProvider: ReadinessCheckStatus,
  }),
  /** Active analysis provider id (`fixture`, `gemini`, …); lets the demo check confirm what is live. */
  aiProviderId: z.string(),
}).meta({ id: 'ReadinessResponse' });
export type ReadinessResponse = z.infer<typeof ReadinessResponse>;
