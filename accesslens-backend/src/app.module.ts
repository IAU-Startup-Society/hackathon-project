import { DynamicModule, Global, Module, type Type } from '@nestjs/common';
import { APP_FILTER, APP_GUARD, APP_PIPE } from '@nestjs/core';
import { ThrottlerModule } from '@nestjs/throttler';
import { LoggerModule } from 'nestjs-pino';
import { AnalysisModule } from './analysis/analysis.module.js';
import { BearerAuthGuard, UserThrottlerGuard } from './auth/auth.guard.js';
import { AuthModule } from './auth/auth.module.js';
import { CheckpointsModule } from './checkpoints/checkpoints.module.js';
import { UploadsModule } from './media/uploads.module.js';
import { ToursModule } from './tours/tours.module.js';
import { IndoorModule } from './indoor/indoor.module.js';
import { ProblemDetailsFilter } from './common/problem/problem.filter.js';
import { createValidationPipe } from './common/validation.js';
import { APP_CONFIG, AppConfig } from './config/config.js';
import { DatabaseModule } from './db/database.module.js';
import { HealthController } from './health/health.controller.js';
import { loggerParams } from './logging/logger.js';
import { PlacesModule } from './places/places.module.js';
import { CatalogModule } from './catalog/catalog.module.js';
import { SuitabilityModule } from './suitability/suitability.module.js';
import { ReviewsModule } from './reviews/reviews.module.js';
import { ScansModule } from './scans/scans.module.js';
import { LiveModule } from './live/live.module.js';
import { StorageModule } from './storage/storage.module.js';

@Global()
@Module({})
class ConfigModule {
  static forRoot(config: AppConfig): DynamicModule {
    return {
      module: ConfigModule,
      providers: [{ provide: APP_CONFIG, useValue: config }],
      exports: [APP_CONFIG],
    };
  }
}

@Module({})
export class AppModule {
  /** `extraControllers` is for tests only (e.g. a throttled probe route). */
  static forRoot(config: AppConfig, extraControllers: Type[] = []): DynamicModule {
    return {
      module: AppModule,
      imports: [
        ConfigModule.forRoot(config),
        LoggerModule.forRoot(loggerParams(config)),
        // 07 §3.3: other endpoints 120 requests/minute, keyed by user id once authenticated.
        ThrottlerModule.forRoot([{ name: 'default', ttl: 60_000, limit: config.RATE_LIMIT_PER_MINUTE }]),
        DatabaseModule,
        StorageModule,
        AuthModule,
        AnalysisModule,
        PlacesModule,
        CatalogModule,
        SuitabilityModule,
        ReviewsModule,
        ScansModule,
        LiveModule,
        CheckpointsModule,
        UploadsModule,
        ToursModule,
        IndoorModule,
      ],
      controllers: [HealthController, ...extraControllers],
      providers: [
        { provide: APP_PIPE, useFactory: createValidationPipe },
        { provide: APP_FILTER, useClass: ProblemDetailsFilter },
        // Order matters: authenticate first, so the throttler can key by user.
        { provide: APP_GUARD, useClass: BearerAuthGuard },
        { provide: APP_GUARD, useClass: UserThrottlerGuard },
      ],
    };
  }
}
