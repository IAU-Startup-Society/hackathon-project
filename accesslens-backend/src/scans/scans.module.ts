import { Module } from '@nestjs/common';
import { AnalysisModule } from '../analysis/analysis.module.js';
import { PlacesModule } from '../places/places.module.js';
import { ScanStore } from './scan.store.js';
import { ScansController } from './scans.controller.js';

@Module({
  imports: [AnalysisModule, PlacesModule],
  controllers: [ScansController],
  providers: [ScanStore],
})
export class ScansModule {}
