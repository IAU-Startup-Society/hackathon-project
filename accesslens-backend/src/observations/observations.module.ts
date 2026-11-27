import { Module } from '@nestjs/common';
import { PlacesModule } from '../places/places.module.js';
import { ObservationsController } from './observations.controller.js';
import { ObservationFactsService } from './observation-facts.service.js';
import { ObservationsService } from './observations.service.js';

@Module({
  imports: [PlacesModule],
  controllers: [ObservationsController],
  providers: [ObservationsService, ObservationFactsService],
  exports: [ObservationsService],
})
export class ObservationsModule {}
