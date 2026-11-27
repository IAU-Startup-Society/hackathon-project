import { Module } from '@nestjs/common';
import { PlacesModule } from '../places/places.module.js';
import { SuitabilityController } from './suitability.controller.js';
import { SuitabilityService } from './suitability.service.js';

@Module({
  imports: [PlacesModule],
  controllers: [SuitabilityController],
  providers: [SuitabilityService],
})
export class SuitabilityModule {}
