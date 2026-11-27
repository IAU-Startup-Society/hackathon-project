/**
 * Analysis limits and the global daily AI budget (07 §3.3, P02-T05). Counted from `ai_analyses`
 * (provider attempts only), so they hold across restarts. Known gap: deleting a scan deletes its
 * analyses and therefore frees quota; acceptable for the hackathon, revisit with Phase 06 accounts.
 * One concurrent analysis per user is enforced in memory by the scans service (single process).
 */
import { Inject, Injectable } from '@nestjs/common';
import type { UserRole } from '@accesslens/contracts';
import pg from 'pg';
import { APP_CONFIG, type AppConfig } from '../config/config.js';
import { PG_POOL } from '../db/database.js';

export type LimitVerdict =
  | { ok: true }
  | { ok: false; code: 'rate_limited'; retryAfterSeconds: number; detail: string }
  | { ok: false; code: 'analysis_budget_exceeded'; detail: string };

const ATTEMPT_STATUSES = `('succeeded','invalid_output','provider_error','timeout')`;

export function secondsUntilUtcMidnight(now = new Date()): number {
  const next = Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate() + 1);
  return Math.max(1, Math.ceil((next - now.getTime()) / 1000));
}

@Injectable()
export class AnalysisLimits {
  constructor(
    @Inject(PG_POOL) private readonly pool: pg.Pool,
    @Inject(APP_CONFIG) private readonly config: AppConfig,
  ) {}

  dailyLimitFor(role: UserRole): number {
    return role === 'viewer' ? this.config.ANALYSES_PER_DAY_GUEST : this.config.ANALYSES_PER_DAY_CONTRIBUTOR;
  }

  /** Checks per-minute and per-day user limits, then the global budget (skipped for the fixture provider). */
  async check(user: { id: string; role: UserRole }, opts: { costsMoney: boolean }): Promise<LimitVerdict> {
    const { rows } = await this.pool.query<{ minute: number; day: number }>(
      `SELECT
         count(*) FILTER (WHERE a.created_at > now() - interval '1 minute')::int AS minute,
         count(*) FILTER (WHERE a.created_at >= (date_trunc('day', now() AT TIME ZONE 'UTC') AT TIME ZONE 'UTC'))::int AS day
       FROM ai_analyses a
       JOIN scan_frames f ON f.id = a.scan_frame_id
       JOIN scans s ON s.id = f.scan_id
       WHERE s.owner_id = $1 AND a.status IN ${ATTEMPT_STATUSES}`,
      [user.id],
    );
    const { minute, day } = rows[0] ?? { minute: 0, day: 0 };
    if (minute >= this.config.ANALYSES_PER_MINUTE) {
      return { ok: false, code: 'rate_limited', retryAfterSeconds: 60, detail: 'Too many analyses in the last minute.' };
    }
    if (day >= this.dailyLimitFor(user.role)) {
      return { ok: false, code: 'rate_limited', retryAfterSeconds: secondsUntilUtcMidnight(), detail: 'Daily analysis limit reached.' };
    }
    if (opts.costsMoney) {
      const capMicro = Math.round(this.config.AI_DAILY_BUDGET_USD * 1_000_000);
      const spent = await this.pool.query<{ micro: string | null }>(
        `SELECT sum(cost_estimate_micro_usd)::text AS micro FROM ai_analyses
         WHERE created_at >= (date_trunc('day', now() AT TIME ZONE 'UTC') AT TIME ZONE 'UTC')`,
      );
      if (Number(spent.rows[0]?.micro ?? 0) >= capMicro) {
        return { ok: false, code: 'analysis_budget_exceeded', detail: 'The daily analysis budget is used up. Add features manually.' };
      }
    }
    return { ok: true };
  }
}
