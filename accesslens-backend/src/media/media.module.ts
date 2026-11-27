import { Module } from '@nestjs/common';
import { MediaService } from './media.service.js';

/** Private image pipeline. Storage (StorageModule) and the database are global modules. */
@Module({
  providers: [MediaService],
  exports: [MediaService],
})
export class MediaModule {}
