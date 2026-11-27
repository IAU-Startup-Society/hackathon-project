import { Module, type OnModuleInit } from '@nestjs/common';
import { HttpAdapterHost } from '@nestjs/core';
import { UPLOAD_MAX_BYTES, UPLOAD_MIME_TYPES } from '@accesslens/contracts';
import type { FastifyInstance } from 'fastify';
import { PlacesModule } from '../places/places.module.js';
import { UploadsController } from './uploads.controller.js';
import { UploadsService } from './uploads.service.js';
import { MediaUrlSigner } from './uploads.signing.js';

/** Presigned uploads and signed media reads (Phase 04, on top of Phase 02's MediaModule pipeline). */
@Module({
  imports: [PlacesModule],
  controllers: [UploadsController],
  providers: [UploadsService, MediaUrlSigner],
  exports: [MediaUrlSigner],
})
export class UploadsModule implements OnModuleInit {
  constructor(private readonly adapterHost: HttpAdapterHost) {}

  /** Raw image bodies for the signed PUT (only these types; limit = the largest upload kind). */
  onModuleInit(): void {
    const fastify = this.adapterHost.httpAdapter.getInstance<FastifyInstance>();
    if (fastify.hasContentTypeParser(UPLOAD_MIME_TYPES[0])) return;
    fastify.addContentTypeParser(
      [...UPLOAD_MIME_TYPES],
      { parseAs: 'buffer', bodyLimit: Math.max(...Object.values(UPLOAD_MAX_BYTES)) },
      (_req, body, done) => done(null, body),
    );
  }
}
