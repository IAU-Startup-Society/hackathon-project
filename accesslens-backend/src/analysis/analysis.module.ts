import { Module } from '@nestjs/common';
import { APP_CONFIG, type AppConfig } from '../config/config.js';
import { AnalysisService } from './analysis.service.js';
import { FixtureAnalysisProvider, NotImplementedProvider } from './fixture.provider.js';
import { ANALYSIS_PROVIDER } from './provider.js';

@Module({
  providers: [
    {
      provide: ANALYSIS_PROVIDER,
      inject: [APP_CONFIG],
      // AI_PROVIDER selects the adapter (07 §5.6). Gemini arrives in Phase 02.
      useFactory: (config: AppConfig) =>
        config.AI_PROVIDER === 'fixture' ? new FixtureAnalysisProvider() : new NotImplementedProvider('gemini'),
    },
    AnalysisService,
  ],
  exports: [ANALYSIS_PROVIDER, AnalysisService],
})
export class AnalysisModule {}
