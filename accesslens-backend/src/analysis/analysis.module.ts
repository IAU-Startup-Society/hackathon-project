import { Module } from '@nestjs/common';
import { APP_CONFIG, type AppConfig } from '../config/config.js';
import { AnalysisLimits } from './analysis-limits.js';
import { AnalysisService } from './analysis.service.js';
import { FixtureAnalysisProvider } from './fixture.provider.js';
import { GeminiAnalysisProvider } from './gemini.provider.js';
import { ANALYSIS_PROVIDER } from './provider.js';

@Module({
  providers: [
    {
      provide: ANALYSIS_PROVIDER,
      inject: [APP_CONFIG],
      // AI_PROVIDER selects the adapter (07 §5.6). Config validation requires GEMINI_API_KEY for gemini.
      useFactory: (config: AppConfig) =>
        config.AI_PROVIDER === 'gemini'
          ? new GeminiAnalysisProvider({
              apiKey: config.GEMINI_API_KEY!,
              model: config.GEMINI_MODEL,
              ...(config.GEMINI_BASE_URL ? { baseUrl: config.GEMINI_BASE_URL } : {}),
            })
          : new FixtureAnalysisProvider(),
    },
    AnalysisService,
    AnalysisLimits,
  ],
  exports: [ANALYSIS_PROVIDER, AnalysisService, AnalysisLimits],
})
export class AnalysisModule {}
