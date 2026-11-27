import { Module } from '@nestjs/common';
import { PlacesModule } from '../places/places.module.js';
import { CheckpointsController } from './checkpoints.controller.js';
import { CheckpointsRepository } from './checkpoints.repository.js';
import { CheckpointsService } from './checkpoints.service.js';

@Module({
  imports: [PlacesModule],
  controllers: [CheckpointsController],
  providers: [CheckpointsRepository, CheckpointsService],
  exports: [CheckpointsRepository, CheckpointsService],
})
export class CheckpointsModule {}
