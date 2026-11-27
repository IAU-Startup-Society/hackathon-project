import { Controller, Get, Inject, Res } from '@nestjs/common';
import type { HealthResponse, ReadinessCheckStatus, ReadinessResponse } from '@accesslens/contracts';
import { SkipThrottle } from '@nestjs/throttler';
import type { FastifyReply } from 'fastify';
import pg from 'pg';
import { ANALYSIS_PROVIDER, type KeyframeAnalysisProvider } from '../analysis/provider.js';
import { Public } from '../auth/auth-user.js';
import { PG_POOL } from '../db/database.js';
import { STORAGE_SERVICE, type StorageService } from '../storage/storage.service.js';

const CHECK_TIMEOUT_MS = 2_500;

function withTimeout<T>(p: Promise<T>, ms: number): Promise<T> {
  return Promise.race([
    p,
    new Promise<never>((_, reject) => setTimeout(() => reject(new Error('timeout')), ms).unref()),
  ]);
}

@Public()
@SkipThrottle()
@Controller()
export class HealthController {
  constructor(
    @Inject(PG_POOL) private readonly pool: pg.Pool,
    @Inject(STORAGE_SERVICE) private readonly storage: StorageService,
    @Inject(ANALYSIS_PROVIDER) private readonly provider: KeyframeAnalysisProvider,
  ) {}

  /** getHealth — liveness only; no dependencies checked. */
  @Get('health')
  health(): HealthResponse {
    return { status: 'ok' };
  }

  /**
   * getReadiness — contract `ReadinessResponse` (deviation D7): 200 when ready, 503 with the
   * same body when not. Never contains secret values or error details.
   */
  @Get('ready')
  async ready(@Res({ passthrough: true }) reply: FastifyReply): Promise<ReadinessResponse> {
    const [database, storage] = await Promise.all([this.checkDatabase(), this.checkStorage()]);
    const aiProvider = this.provider.readiness();
    const ready = database === 'ok' && storage === 'ok' && aiProvider === 'ok';
    void reply.status(ready ? 200 : 503);
    return {
      status: ready ? 'ready' : 'not_ready',
      checks: { database, storage, aiProvider },
      aiProviderId: this.provider.id,
    };
  }

  /** ok = reachable and PostGIS installed. */
  private async checkDatabase(): Promise<ReadinessCheckStatus> {
    try {
      const res = await withTimeout(
        this.pool.query<{ ok: boolean }>("SELECT EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'postgis') AS ok"),
        CHECK_TIMEOUT_MS,
      );
      return res.rows[0]?.ok ? 'ok' : 'error';
    } catch {
      return 'error';
    }
  }

  private async checkStorage(): Promise<ReadinessCheckStatus> {
    try {
      await withTimeout(this.storage.checkWritable(), CHECK_TIMEOUT_MS);
      return 'ok';
    } catch {
      return 'error';
    }
  }
}
