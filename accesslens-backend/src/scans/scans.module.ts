import { Module } from '@nestjs/common';
import { AnalysisModule } from '../analysis/analysis.module.js';
import { MediaModule } from '../media/media.module.js';
import { ObservationsModule } from '../observations/observations.module.js';
import { PlacesModule } from '../places/places.module.js';
import { ScansController } from './scans.controller.js';
import { ScansService } from './scans.service.js';

/** Imports ObservationsModule so its controller is registered without touching app.module.ts. */
@Module({
  imports: [AnalysisModule, MediaModule, PlacesModule, ObservationsModule],
  controllers: [ScansController],
  providers: [ScansService],
})
export class ScansModule {}
