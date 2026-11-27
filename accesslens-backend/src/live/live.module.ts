import { Module } from '@nestjs/common';
import { AnalysisModule } from '../analysis/analysis.module.js';
import { ANALYSIS_PROVIDER, type KeyframeAnalysisProvider } from '../analysis/provider.js';
import { APP_CONFIG, type AppConfig } from '../config/config.js';
import { PG_POOL } from '../db/database.js';
import { LiveController } from './live.controller.js';
import { LiveService } from './live.service.js';

/** Live 2.0 stateless live-frame analysis (docs/live-2/04). Reuses the configured AI provider adapter. */
@Module({
  imports: [AnalysisModule],
  controllers: [LiveController],
  providers: [
    {
      provide: LiveService,
      inject: [ANALYSIS_PROVIDER, PG_POOL, APP_CONFIG],
      useFactory: (provider: KeyframeAnalysisProvider, pool: import('pg').Pool, config: AppConfig) => new LiveService(provider, pool, config),
    },
  ],
})
export class LiveModule {}
