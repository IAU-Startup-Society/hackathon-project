import { Module } from '@nestjs/common';
import { PlacesWriteController } from './places-write.controller.js';
import { PlacesWriteRepository } from './places-write.repository.js';
import { PlacesWriteService } from './places-write.service.js';
import { PlacesModule } from './places.module.js';

/** Place creation (Phase 02, ADR-021). Registered through ScansModule to keep app.module.ts untouched. */
@Module({
  imports: [PlacesModule],
  controllers: [PlacesWriteController],
  providers: [PlacesWriteRepository, PlacesWriteService],
})
export class PlacesWriteModule {}
