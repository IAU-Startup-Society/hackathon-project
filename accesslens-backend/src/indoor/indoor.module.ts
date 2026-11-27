import { Module } from '@nestjs/common';
import { PlacesModule } from '../places/places.module.js';
import { IndoorController } from './indoor.controller.js';
import { IndoorRepository } from './indoor.repository.js';
import { IndoorService } from './indoor.service.js';

@Module({
  imports: [PlacesModule],
  controllers: [IndoorController],
  providers: [IndoorRepository, IndoorService],
})
export class IndoorModule {}
