import '@fastify/multipart';
import { Body, Controller, Delete, Get, HttpCode, Param, Post, Req, Res } from '@nestjs/common';
import {
  CreateManualObservationRequest,
  CreateScanRequest,
  FRAME_IMAGE_PART,
  FRAME_META_PART,
  FrameMeta,
  KEYFRAME_MAX_BYTES,
  KEYFRAME_MAX_LONG_EDGE_PX,
  type KeyframeAnalysisResponse,
  type Observation,
  PublishScanRequest,
  type PublishScanResponse,
  type ScanCreated,
  type ScanDetail,
  ScanIdParams,
} from '@accesslens/contracts';
import type { FastifyReply } from 'fastify';
import { isJpeg, jpegSize } from '../analysis/jpeg.js';
import { type AuthenticatedRequest, type AuthUser, CurrentUser } from '../auth/auth-user.js';
import { ProblemException, ValidationProblemException } from '../common/problem/problem.js';
import { issuesToProblem } from '../common/validation.js';
import { ObservationsService } from '../observations/observations.service.js';
import { RateLimitedException, ScansService } from './scans.service.js';

const META_MAX_BYTES = 16_384;

/** Multipart limits for the frame route (registered in bootstrap.ts). */
export const FRAME_MULTIPART_LIMITS = {
  fileSize: KEYFRAME_MAX_BYTES,
  files: 1,
  fields: 2,
  fieldSize: META_MAX_BYTES,
  parts: 3,
  headerPairs: 100,
};

const missing = (part: string) =>
  new ValidationProblemException([{ pointer: `/body/${part}`, message: 'Required multipart part is missing' }]);

@Controller('scans')
export class ScansController {
  constructor(
    private readonly scans: ScansService,
    private readonly observations: ObservationsService,
  ) {}

  /** createScan — 201 ScanCreated */
  @Post()
  @HttpCode(201)
  create(@CurrentUser() user: AuthUser, @Body({ schema: CreateScanRequest }) body: CreateScanRequest): Promise<ScanCreated> {
    return this.scans.create(user, body);
  }

  /** getScan — owner only */
  @Get(':scanId')
  detail(@CurrentUser() user: AuthUser, @Param({ schema: ScanIdParams }) params: ScanIdParams): Promise<ScanDetail> {
    return this.scans.detail(user, params.scanId);
  }

  /** deleteScan — 204 */
  @Delete(':scanId')
  @HttpCode(204)
  async remove(@CurrentUser() user: AuthUser, @Param({ schema: ScanIdParams }) params: ScanIdParams): Promise<void> {
    await this.scans.delete(user, params.scanId);
  }

  /** createManualObservation — 201 Observation (private, confirmed) */
  @Post(':scanId/observations')
  @HttpCode(201)
  manual(
    @CurrentUser() user: AuthUser,
    @Param({ schema: ScanIdParams }) params: ScanIdParams,
    @Body({ schema: CreateManualObservationRequest }) body: CreateManualObservationRequest,
  ): Promise<Observation> {
    return this.observations.createManual(user, params.scanId, body);
  }

  /** publishScan — contributors only */
  @Post(':scanId/publish')
  @HttpCode(200)
  publish(
    @CurrentUser() user: AuthUser,
    @Param({ schema: ScanIdParams }) params: ScanIdParams,
    @Body({ schema: PublishScanRequest }) body: PublishScanRequest,
  ): Promise<PublishScanResponse> {
    return this.observations.publish(user, params.scanId, body);
  }

  /** analyzeFrame — multipart `image` (JPEG ≤ 1.5 MB, ≤ 2048 px) + `meta` (FrameMeta JSON) → 200 */
  @Post(':scanId/frames')
  @HttpCode(200)
  async analyzeFrame(
    @CurrentUser() user: AuthUser,
    @Param({ schema: ScanIdParams }) params: ScanIdParams,
    @Req() req: AuthenticatedRequest,
    @Res({ passthrough: true }) reply: FastifyReply,
  ): Promise<KeyframeAnalysisResponse> {
    // Ownership first, so other users learn nothing from validation errors.
    await this.scans.requireOwned(params.scanId, user.id);
    if (!req.isMultipart()) {
      throw new ProblemException('unsupported_media_type', 'Send multipart/form-data with "image" and "meta".');
    }

    let image: Buffer | undefined;
    let metaRaw: string | undefined;
    for await (const part of req.parts()) {
      if (part.type === 'file' && part.fieldname === FRAME_IMAGE_PART && !image) {
        image = await part.toBuffer(); // throws 413 above KEYFRAME_MAX_BYTES
      } else if (part.type === 'field' && part.fieldname === FRAME_META_PART && metaRaw === undefined) {
        // @fastify/multipart already parses a field sent as `Content-Type: application/json` (the contract's
        // encoding, and what the generated Swift client sends); re-serialise it so both forms validate the same way.
        metaRaw = typeof part.value === 'string' ? part.value : JSON.stringify(part.value);
      } else {
        if (part.type === 'file') part.file.resume();
        throw new ValidationProblemException([{ pointer: `/body/${part.fieldname}`, message: 'Unexpected multipart part' }]);
      }
    }
    if (metaRaw === undefined) throw missing(FRAME_META_PART);
    if (!image) throw missing(FRAME_IMAGE_PART);

    let metaJson: unknown;
    try {
      metaJson = JSON.parse(metaRaw);
    } catch {
      throw new ValidationProblemException([{ pointer: '/body/meta', message: 'meta must be JSON' }]);
    }
    const parsed = FrameMeta.safeParse(metaJson);
    if (!parsed.success) throw issuesToProblem(parsed.error.issues, 'body/meta');
    const meta = parsed.data;

    // Cheap header checks before decoding (the media pipeline re-checks by decoding).
    if (!isJpeg(image)) throw new ProblemException('unsupported_media_type', 'The image must be a JPEG.');
    const size = jpegSize(image);
    if (size && Math.max(size.width, size.height) > KEYFRAME_MAX_LONG_EDGE_PX) {
      throw new ProblemException('payload_too_large', `The long edge must be at most ${KEYFRAME_MAX_LONG_EDGE_PX} px.`);
    }
    if (size && (size.width !== meta.imageWidth || size.height !== meta.imageHeight)) {
      throw new ValidationProblemException([
        { pointer: '/body/meta/imageWidth', message: `does not match the JPEG (${size.width}×${size.height})` },
      ]);
    }

    try {
      // Not tied to the client connection: if the app leaves Lens, the result is still stored privately (02 §5).
      return await this.scans.analyzeFrame(user, params.scanId, image, meta);
    } catch (e) {
      if (e instanceof RateLimitedException) reply.header('Retry-After', String(e.retryAfterSeconds));
      throw e;
    }
  }
}
