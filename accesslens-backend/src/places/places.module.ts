import { Module } from '@nestjs/common';
import { PlaceFactsRepository } from './place-facts.repository.js';
import { PlacesController } from './places.controller.js';
import { PlacesRepository } from './places.repository.js';
import { PlacesService } from './places.service.js';

@Module({
  controllers: [PlacesController],
  providers: [PlacesRepository, PlacesService, PlaceFactsRepository],
  exports: [PlacesRepository, PlacesService, PlaceFactsRepository],
})
export class PlacesModule {}
