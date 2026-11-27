import { Body, Controller, Get, Headers, HttpCode, Inject, Param, Post, Put, Query, Req, Res } from '@nestjs/common';
import { CreateUploadRequest, MediaIdParams, type UploadCompleted, type UploadCreated } from '@accesslens/contracts';
import type { FastifyReply, FastifyRequest } from 'fastify';
import { z } from 'zod';
import { type AuthUser, CurrentUser, Public } from '../auth/auth-user.js';
import { APP_CONFIG, type AppConfig } from '../config/config.js';
import { READ_URL_TTL_S } from './uploads.signing.js';
import { UploadsService } from './uploads.service.js';

/** Query of the opaque signed URLs (not part of the public contract, like an object-store URL). */
const SignedPutQuery = z.object({ exp: z.coerce.number().int(), sig: z.string().min(1).max(128) });
const SignedReadQuery = SignedPutQuery.extend({ v: z.enum(['display', 'thumb']) });

@Controller('media')
export class UploadsController {
  constructor(
    private readonly uploads: UploadsService,
    @Inject(APP_CONFIG) private readonly config: AppConfig,
  ) {}

  /** createUpload — 201 UploadCreated (contributor) */
  @Post('uploads')
  @HttpCode(201)
  create(@CurrentUser() user: AuthUser, @Body({ schema: CreateUploadRequest }) body: CreateUploadRequest): Promise<UploadCreated> {
    return this.uploads.create(user, body, this.config.APP_ENV !== 'production');
  }

  /** The pre-signed PUT target for the local storage driver. Authorised by the signature only. */
  @Public()
  @Put('uploads/:mediaId')
  @HttpCode(204)
  async put(
    @Param({ schema: MediaIdParams }) params: MediaIdParams,
    @Query({ schema: SignedPutQuery }) q: z.infer<typeof SignedPutQuery>,
    @Headers('content-type') contentType: string | undefined,
    @Req() req: FastifyRequest,
  ): Promise<void> {
    await this.uploads.receive(params.mediaId, q, contentType, req.body);
  }

  /** completeUpload — 200 ready | rejected; 409 when the bytes were not PUT yet */
  @Post(':mediaId/complete')
  @HttpCode(200)
  complete(@CurrentUser() user: AuthUser, @Param({ schema: MediaIdParams }) params: MediaIdParams): Promise<UploadCompleted> {
    return this.uploads.complete(user, params.mediaId);
  }

  /** Signed, short-lived read URL embedded in tour detail responses. */
  @Public()
  @Get(':mediaId/content')
  async content(
    @Param({ schema: MediaIdParams }) params: MediaIdParams,
    @Query({ schema: SignedReadQuery }) q: z.infer<typeof SignedReadQuery>,
    @Res() reply: FastifyReply,
  ): Promise<void> {
    const bytes = await this.uploads.content(params.mediaId, q);
    await reply
      .header('content-type', 'image/jpeg')
      .header('cache-control', `private, max-age=${READ_URL_TTL_S}`)
      .header('x-content-type-options', 'nosniff')
      .send(bytes);
  }
}
