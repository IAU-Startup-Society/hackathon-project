import { Module } from '@nestjs/common';
import { CheckpointsModule } from '../checkpoints/checkpoints.module.js';
import { UploadsModule } from '../media/uploads.module.js';
import { PlacesModule } from '../places/places.module.js';
import { ToursController } from './tours.controller.js';
import { ToursRepository } from './tours.repository.js';
import { ToursService } from './tours.service.js';

@Module({
  imports: [PlacesModule, CheckpointsModule, UploadsModule],
  controllers: [ToursController],
  providers: [ToursRepository, ToursService],
  exports: [ToursRepository, ToursService],
})
export class ToursModule {}
