import '@fastify/multipart';
import { Controller, HttpCode, Post, Req, Res } from '@nestjs/common';
import {
  LIVE_FRAME_MAX_BYTES,
  LIVE_FRAME_MAX_LONG_EDGE_PX,
  LIVE_IMAGE_PART,
  LIVE_META_PART,
  type LiveAnalysisResponse,
  LiveFrameMeta,
} from '@accesslens/contracts';
import type { FastifyReply } from 'fastify';
import { isJpeg, jpegSize } from '../analysis/jpeg.js';
import { type AuthenticatedRequest, type AuthUser, CurrentUser } from '../auth/auth-user.js';
import { ProblemException, ValidationProblemException } from '../common/problem/problem.js';
import { issuesToProblem } from '../common/validation.js';
import { RateLimitedException } from '../scans/scans.service.js';
import { LiveService } from './live.service.js';

const META_MAX_BYTES = 16_384;

const missing = (part: string) =>
  new ValidationProblemException([{ pointer: `/body/${part}`, message: 'Required multipart part is missing' }]);

@Controller('live')
export class LiveController {
  constructor(private readonly live: LiveService) {}

  /** analyzeLiveFrame — multipart `image` (JPEG ≤ 400 kB, ≤ 1024 px) + `meta` (LiveFrameMeta JSON) → 200. Stateless. */
  @Post('frames')
  @HttpCode(200)
  async analyze(
    @CurrentUser() user: AuthUser,
    @Req() req: AuthenticatedRequest,
    @Res({ passthrough: true }) reply: FastifyReply,
  ): Promise<LiveAnalysisResponse> {
    if (!req.isMultipart()) {
      throw new ProblemException('unsupported_media_type', 'Send multipart/form-data with "image" and "meta".');
    }
    let image: Buffer | undefined;
    let metaRaw: string | undefined;
    for await (const part of req.parts({
      limits: { fileSize: LIVE_FRAME_MAX_BYTES, files: 1, fields: 2, fieldSize: META_MAX_BYTES, parts: 3, headerPairs: 100 },
    })) {
      if (part.type === 'file' && part.fieldname === LIVE_IMAGE_PART && !image) {
        image = await part.toBuffer(); // throws 413 above the limit
      } else if (part.type === 'field' && part.fieldname === LIVE_META_PART && metaRaw === undefined) {
        metaRaw = typeof part.value === 'string' ? part.value : JSON.stringify(part.value);
      } else {
        if (part.type === 'file') part.file.resume();
        throw new ValidationProblemException([{ pointer: `/body/${part.fieldname}`, message: 'Unexpected multipart part' }]);
      }
    }
    if (metaRaw === undefined) throw missing(LIVE_META_PART);
    if (!image) throw missing(LIVE_IMAGE_PART);
    let metaJson: unknown;
    try {
      metaJson = JSON.parse(metaRaw);
    } catch {
      throw new ValidationProblemException([{ pointer: '/body/meta', message: 'meta must be JSON' }]);
    }
    const parsed = LiveFrameMeta.safeParse(metaJson);
    if (!parsed.success) throw issuesToProblem(parsed.error.issues, 'body/meta');
    const meta = parsed.data;

    if (!isJpeg(image)) throw new ProblemException('unsupported_media_type', 'The image must be a JPEG.');
    const size = jpegSize(image);
    if (size && Math.max(size.width, size.height) > LIVE_FRAME_MAX_LONG_EDGE_PX) {
      throw new ProblemException('payload_too_large', `The long edge must be at most ${LIVE_FRAME_MAX_LONG_EDGE_PX} px.`);
    }
    if (size && (size.width !== meta.imageWidth || size.height !== meta.imageHeight)) {
      throw new ValidationProblemException([
        { pointer: '/body/meta/imageWidth', message: `does not match the JPEG (${size.width}×${size.height})` },
      ]);
    }
    try {
      return await this.live.analyze(user, image, meta);
    } catch (e) {
      if (e instanceof RateLimitedException) reply.header('Retry-After', String(e.retryAfterSeconds));
      throw e;
    }
  }
}
