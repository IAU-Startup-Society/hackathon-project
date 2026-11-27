/**
 * Live 2.0 stateless live-frame analysis (docs/live-2/phases/phase-05-cloud-semantic-fusion.md).
 *
 * - Nothing is persisted: no media asset, scan, analysis or observation row; the image is re-encoded
 *   (metadata stripped), sent once, and dropped. Logs carry counts and latency only.
 * - One live request in flight per user (409 analysis_in_progress), per-minute and per-day limits held in
 *   memory (single process; reset on restart — documented hackathon limitation), and the live spend
 *   estimate counts against the global AI_DAILY_BUDGET_USD together with keyframe analyses.
 * - A short deadline (LIVE_DEADLINE_MS): a late answer is useless to the overlay.
 */
import { Inject, Injectable, Logger } from '@nestjs/common';
import {
  LIVE_DEADLINE_MS,
  LIVE_FRAME_MAX_LONG_EDGE_PX,
  LIVE_PROMPT_VERSION,
  LIVE_SCHEMA_VERSION,
  type LiveAnalysisResponse,
  type LiveFrameMeta,
} from '@accesslens/contracts';
import pg from 'pg';
import { ANALYSIS_PROVIDER, InvalidProviderOutputError, type KeyframeAnalysisProvider, ProviderUnavailableError } from '../analysis/provider.js';
import { GeminiAnalysisProvider } from '../analysis/gemini.provider.js';
import { secondsUntilUtcMidnight } from '../analysis/analysis-limits.js';
import { LIVE_2026_11_1 } from '../analysis/prompts/live-2026.11-1.js';
import { ProblemException } from '../common/problem/problem.js';
import { APP_CONFIG, type AppConfig } from '../config/config.js';
import { PG_POOL } from '../db/database.js';
import { ImageRejectedError, reencodeImage } from '../media/image-processing.js';
import { RateLimitedException } from '../scans/scans.service.js';
import { LIVE_FIXTURE_MODEL, liveFixtureOutput } from './live-fixture.js';
import { buildLiveUserTurn, geminiLiveResponseSchema, liveNotices, mapLiveOutput } from './live-mapping.js';

interface UserWindow {
  minute: number[];
  day: { key: string; count: number };
}

const utcDayKey = (now: number) => new Date(now).toISOString().slice(0, 10);

@Injectable()
export class LiveService {
  private readonly logger = new Logger(LiveService.name);
  private readonly inFlight = new Set<string>();
  private readonly windows = new Map<string, UserWindow>();
  /** Estimated live spend today (micro-USD), in memory. */
  private spend = { key: '', micro: 0 };

  constructor(
    @Inject(ANALYSIS_PROVIDER) private readonly provider: KeyframeAnalysisProvider,
    @Inject(PG_POOL) private readonly pool: pg.Pool,
    @Inject(APP_CONFIG) private readonly config: AppConfig,
    private readonly now: () => number = Date.now,
    /** Provider deadline; injectable for tests. */
    private readonly deadlineMs: number = LIVE_DEADLINE_MS,
  ) {}

  get isFixture(): boolean {
    return this.provider.id === 'fixture';
  }

  async analyze(user: { id: string }, image: Buffer, meta: LiveFrameMeta): Promise<LiveAnalysisResponse> {
    if (this.inFlight.has(user.id)) throw new ProblemException('analysis_in_progress');
    this.inFlight.add(user.id);
    try {
      this.takeQuota(user.id);
      if (!this.isFixture) await this.checkBudget();

      let jpeg: Buffer;
      try {
        jpeg = (await reencodeImage(image, { maxLongEdge: LIVE_FRAME_MAX_LONG_EDGE_PX, maxInputPixels: 4_000_000, quality: 80 })).jpeg;
      } catch (e) {
        if (e instanceof ImageRejectedError) throw new ProblemException('unsupported_media_type', e.message);
        throw e;
      }

      const started = this.now();
      const raw = await this.callProvider(jpeg, meta);
      const mapping = raw.declined ? { sceneQuality: 'not_relevant' as const, observations: [], sceneTextFlagged: false, dropped: 0 } : mapLiveOutput(raw.parsed, new Set((meta.localDetections ?? []).map((d) => d.trackRef)));
      if (!mapping) throw new ProblemException('analysis_invalid_output');
      if (raw.costMicro > 0) this.addSpend(raw.costMicro);
      this.logger.log(
        { live: true, provider: this.provider.id, observations: mapping.observations.length, dropped: mapping.dropped, latencyMs: raw.latencyMs, costMicroUsd: raw.costMicro },
        'Live frame analysed',
      );
      return {
        schemaVersion: LIVE_SCHEMA_VERSION,
        frameId: meta.frameId,
        provider: this.provider.id,
        model: raw.model,
        promptVersion: LIVE_PROMPT_VERSION,
        isFixture: this.isFixture,
        latencyMs: Math.max(0, Math.round(raw.latencyMs || this.now() - started)),
        sceneQuality: mapping.sceneQuality,
        observations: mapping.observations,
        notices: liveNotices(mapping),
      };
    } finally {
      this.inFlight.delete(user.id);
    }
  }

  private async callProvider(jpeg: Buffer, meta: LiveFrameMeta): Promise<{ parsed: unknown; declined?: string; model: string; latencyMs: number; costMicro: number }> {
    if (this.isFixture) {
      return { parsed: liveFixtureOutput(meta), model: LIVE_FIXTURE_MODEL, latencyMs: 0, costMicro: 0 };
    }
    if (!(this.provider instanceof GeminiAnalysisProvider)) throw new ProblemException('analysis_provider_unavailable');
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(new Error('deadline')), this.deadlineMs);
    try {
      const r = await this.provider.generateStructured(
        { systemInstruction: LIVE_2026_11_1, userText: buildLiveUserTurn(meta), jpeg, responseJsonSchema: geminiLiveResponseSchema() },
        { signal: controller.signal, deadlineMs: this.deadlineMs },
      );
      return {
        parsed: r.parsed,
        ...(r.declined ? { declined: r.declined } : {}),
        model: r.model,
        latencyMs: r.latencyMs,
        costMicro: Math.max(0, Math.round(r.costEstimateMicroUsd ?? 0)),
      };
    } catch (e) {
      if (controller.signal.aborted) throw new ProblemException('analysis_timeout');
      if (e instanceof InvalidProviderOutputError) throw new ProblemException('analysis_invalid_output');
      if (e instanceof ProviderUnavailableError) {
        this.logger.warn({ live: true, err: e.message }, 'Live provider unavailable');
        throw new ProblemException('analysis_provider_unavailable', 'The analysis service is not available.');
      }
      throw e;
    } finally {
      clearTimeout(timer);
    }
  }

  /** Sliding one-minute window + UTC-day counter per user; throws RateLimitedException (sets Retry-After). */
  takeQuota(userId: string): void {
    const now = this.now();
    const key = utcDayKey(now);
    const w = this.windows.get(userId) ?? { minute: [], day: { key, count: 0 } };
    w.minute = w.minute.filter((t) => now - t < 60_000);
    if (w.day.key !== key) w.day = { key, count: 0 };
    if (w.minute.length >= this.config.LIVE_ANALYSES_PER_MINUTE) {
      const retry = Math.max(1, Math.ceil((60_000 - (now - w.minute[0]!)) / 1000));
      this.windows.set(userId, w);
      throw new RateLimitedException(retry, 'Too many live analyses in the last minute.');
    }
    if (w.day.count >= this.config.LIVE_ANALYSES_PER_DAY) {
      this.windows.set(userId, w);
      throw new RateLimitedException(secondsUntilUtcMidnight(new Date(now)), 'Daily live analysis limit reached.');
    }
    w.minute.push(now);
    w.day.count++;
    this.windows.set(userId, w);
  }

  private addSpend(micro: number): void {
    const key = utcDayKey(this.now());
    if (this.spend.key !== key) this.spend = { key, micro: 0 };
    this.spend.micro += micro;
  }

  /** Global cap: keyframe spend (database) + live spend (memory) ≥ AI_DAILY_BUDGET_USD. */
  private async checkBudget(): Promise<void> {
    const capMicro = Math.round(this.config.AI_DAILY_BUDGET_USD * 1_000_000);
    const { rows } = await this.pool.query<{ micro: string | null }>(
      `SELECT sum(cost_estimate_micro_usd)::text AS micro FROM ai_analyses
       WHERE created_at >= (date_trunc('day', now() AT TIME ZONE 'UTC') AT TIME ZONE 'UTC')`,
    );
    const key = utcDayKey(this.now());
    const live = this.spend.key === key ? this.spend.micro : 0;
    if (Number(rows[0]?.micro ?? 0) + live >= capMicro) {
      throw new ProblemException('analysis_budget_exceeded', 'The daily analysis budget is used up.');
    }
  }
}
