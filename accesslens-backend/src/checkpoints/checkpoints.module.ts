import { Module } from '@nestjs/common';
import { PlacesModule } from '../places/places.module.js';
import { ChainController } from './chain.controller.js';
import { ChainService } from './chain.service.js';
import { CheckpointsController } from './checkpoints.controller.js';
import { CheckpointsRepository } from './checkpoints.repository.js';
import { CheckpointsService } from './checkpoints.service.js';

@Module({
  imports: [PlacesModule],
  controllers: [CheckpointsController, ChainController],
  providers: [CheckpointsRepository, CheckpointsService, ChainService],
  exports: [CheckpointsRepository, CheckpointsService],
})
export class CheckpointsModule {}
