import '@fastify/multipart';
import { Body, Controller, HttpCode, Param, Post, Req } from '@nestjs/common';
import {
  CreateScanRequest,
  FRAME_IMAGE_PART,
  FRAME_META_PART,
  FrameMeta,
  KEYFRAME_MAX_BYTES,
  KEYFRAME_MAX_LONG_EDGE_PX,
  type KeyframeAnalysisResponse,
  type ScanCreated,
  ScanIdParams,
} from '@accesslens/contracts';
import { AnalysisService } from '../analysis/analysis.service.js';
import { isJpeg, jpegSize } from '../analysis/jpeg.js';
import { type AuthenticatedRequest, type AuthUser, CurrentUser } from '../auth/auth-user.js';
import { uuidv7 } from '../common/ids.js';
import { ProblemException, ValidationProblemException } from '../common/problem/problem.js';
import { issuesToProblem } from '../common/validation.js';
import { PlacesRepository } from '../places/places.repository.js';
import { PlacesService } from '../places/places.service.js';
import { SCAN_RETENTION_MS, ScanStore } from './scan.store.js';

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
  /** 07 §3.3: one concurrent analysis per user. */
  private readonly inFlight = new Set<string>();

  constructor(
    private readonly store: ScanStore,
    private readonly analysis: AnalysisService,
    private readonly placesRepo: PlacesRepository,
    private readonly places: PlacesService,
  ) {}

  /** createScan — 201 ScanCreated */
  @Post()
  @HttpCode(201)
  async create(
    @CurrentUser() user: AuthUser,
    @Body({ schema: CreateScanRequest }) body: CreateScanRequest,
  ): Promise<ScanCreated> {
    const include = this.places.includeFixtures;
    if (body.placeId && !(await this.placesRepo.findById(body.placeId, include))) {
      throw new ProblemException('not_found', 'No such place.');
    }
    if (body.checkpointId && !(await this.placesRepo.checkpointExists(body.checkpointId, body.placeId, include))) {
      throw new ProblemException('not_found', 'No such checkpoint for this place.');
    }
    const now = new Date();
    const scan = this.store.create({
      id: uuidv7(),
      ownerId: user.id,
      placeId: body.placeId ?? null,
      checkpointId: body.checkpointId ?? null,
      createdAt: now,
      retentionUntil: new Date(now.getTime() + SCAN_RETENTION_MS),
    });
    return { id: scan.id, retentionUntil: scan.retentionUntil.toISOString() };
  }

  /** analyzeFrame — multipart `image` (JPEG ≤ 1.5 MB, ≤ 2048 px) + `meta` (FrameMeta JSON) → 200 */
  @Post(':scanId/frames')
  @HttpCode(200)
  async analyzeFrame(
    @CurrentUser() user: AuthUser,
    @Param({ schema: ScanIdParams }) params: ScanIdParams,
    @Req() req: AuthenticatedRequest,
  ): Promise<KeyframeAnalysisResponse> {
    const scan = this.store.findOwned(params.scanId, user.id);
    if (!scan) throw new ProblemException('not_found', 'No such scan.');
    if (!req.isMultipart()) {
      throw new ProblemException('unsupported_media_type', 'Send multipart/form-data with "image" and "meta".');
    }

    let image: Buffer | undefined;
    let metaRaw: string | undefined;
    for await (const part of req.parts()) {
      if (part.type === 'file' && part.fieldname === FRAME_IMAGE_PART && !image) {
        image = await part.toBuffer(); // throws 413 above KEYFRAME_MAX_BYTES
      } else if (part.type === 'field' && part.fieldname === FRAME_META_PART && metaRaw === undefined) {
        metaRaw = typeof part.value === 'string' ? part.value : String(part.value);
      } else {
        if (part.type === 'file') part.file.resume();
        throw new ValidationProblemException([
          { pointer: `/body/${part.fieldname}`, message: 'Unexpected multipart part' },
        ]);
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

    const previous = scan.frames.get(meta.clientFrameId);
    if (previous) return previous; // idempotent retry

    if (this.inFlight.has(user.id)) throw new ProblemException('analysis_in_progress');
    this.inFlight.add(user.id);
    try {
      const response = await this.analysis.analyze({
        jpeg: image,
        width: meta.imageWidth,
        height: meta.imageHeight,
        checkpointTypeHint: meta.checkpointTypeHint,
      });
      this.store.saveFrame(scan, meta.clientFrameId, response);
      return response;
    } finally {
      this.inFlight.delete(user.id);
    }
  }
}
