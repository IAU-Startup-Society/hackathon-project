/**
 * Presigned media uploads (P04-T03, 07 §4.8, 09 §6.5) on top of Phase 02's image pipeline
 * (`reencodeImage`, `MEDIA_LIMITS`, `newStorageKey` — reused, not changed):
 *
 *   1. createUpload   → `media_assets` row `pending_upload` + signed PUT URL bound to size and type.
 *   2. PUT bytes       → stored under a staging key (never served); row → `uploaded`.
 *   3. completeUpload → size + SHA-256 check, magic-byte sniffing, sharp re-encode (autoOrient, ALL
 *      metadata dropped — EXIF/GPS/XMP/MakerNote), display version (photo ≤ 2048 px, panorama
 *      ≤ 4096 px and 2:1) + 512 px thumbnail; row → `ready` (metadata_stripped) or `rejected`.
 *
 * Nothing here makes media public; tour publication does, guarded by `public_media_is_clean`.
 */
import { createHash } from 'node:crypto';
import { Inject, Injectable } from '@nestjs/common';
import {
  type CreateUploadRequest,
  UPLOAD_MAX_BYTES,
  type UploadCompleted,
  type UploadCreated,
} from '@accesslens/contracts';
import { and, eq, isNull } from 'drizzle-orm';
import type { AuthUser } from '../auth/auth-user.js';
import { requireContributor } from '../checkpoints/contributor.js';
import { uuidv7 } from '../common/ids.js';
import { ProblemException } from '../common/problem/problem.js';
import { type Database, DRIZZLE } from '../db/database.js';
import { mediaAssets } from '../db/schema-lens.js';
import { PlacesRepository } from '../places/places.repository.js';
import { STORAGE_SERVICE, type StorageService } from '../storage/storage.service.js';
import { ImageRejectedError, reencodeImage } from './image-processing.js';
import { MEDIA_LIMITS, type MediaAssetRow, newStorageKey } from './media.service.js';
import { MediaUrlSigner, stagingKey, thumbnailKey } from './uploads.signing.js';

/** Unfinished uploads are dropped after a day (06 §8 spirit: no orphan private media). */
const PENDING_RETENTION_MS = 24 * 60 * 60 * 1000;
/** Equirectangular panoramas must be 2:1 (09 §6.5), with 1 % tolerance for odd pixel counts. */
const PANORAMA_ASPECT_TOLERANCE = 0.01;

type RejectionReason = NonNullable<UploadCompleted['rejectionReason']>;

@Injectable()
export class UploadsService {
  constructor(
    @Inject(DRIZZLE) private readonly db: Database,
    @Inject(STORAGE_SERVICE) private readonly storage: StorageService,
    private readonly signer: MediaUrlSigner,
    private readonly placesRepo: PlacesRepository,
  ) {}

  async create(user: AuthUser, body: CreateUploadRequest, includeFixtures: boolean): Promise<UploadCreated> {
    requireContributor(user);
    const max = UPLOAD_MAX_BYTES[body.kind];
    if (body.byteSize > max) throw new ProblemException('payload_too_large', `A ${body.kind} must be at most ${max} bytes.`);
    if (body.placeId && !(await this.placesRepo.findById(body.placeId, includeFixtures))) {
      throw new ProblemException('not_found', 'No such place.');
    }
    const id = uuidv7();
    await this.db.insert(mediaAssets).values({
      id,
      ownerId: user.id,
      kind: body.kind,
      storageKey: newStorageKey(body.kind),
      mimeType: body.mimeType,
      byteSize: body.byteSize,
      sha256: Buffer.from(body.sha256, 'hex'),
      status: 'pending_upload',
      visibility: 'private',
      metadataStripped: false,
      redactionStatus: 'pending',
      placeId: body.placeId ?? null,
      retentionUntil: new Date(Date.now() + PENDING_RETENTION_MS),
    });
    const { url, expiresAt } = this.signer.uploadUrl(id, body.byteSize, body.mimeType);
    return {
      mediaId: id,
      upload: { method: 'PUT', url, headers: { 'Content-Type': body.mimeType }, expiresAt: expiresAt.toISOString() },
    };
  }

  private async live(id: string): Promise<MediaAssetRow | null> {
    const [row] = await this.db
      .select()
      .from(mediaAssets)
      .where(and(eq(mediaAssets.id, id), isNull(mediaAssets.deletedAt)))
      .limit(1);
    return row ?? null;
  }

  /** The signed PUT. Authorised by the URL signature (no bearer), like an object-store presigned URL. */
  async receive(id: string, q: { exp: number; sig: string }, contentType: string | undefined, bytes: unknown): Promise<void> {
    const row = await this.live(id);
    const declared = row ? { byteSize: row.byteSize, mimeType: row.mimeType } : null;
    if (!row || !declared || !this.signer.verify(id, 'upload', q.exp, q.sig, declared)) {
      throw new ProblemException('forbidden', 'The upload URL is invalid or has expired.');
    }
    if (row.status !== 'pending_upload' && row.status !== 'uploaded') {
      throw new ProblemException('conflict', 'This upload is already complete.');
    }
    if ((contentType ?? '').split(';')[0]!.trim().toLowerCase() !== row.mimeType) {
      throw new ProblemException('unsupported_media_type', `Content-Type must be ${row.mimeType}.`);
    }
    if (!Buffer.isBuffer(bytes) || bytes.length !== row.byteSize) {
      throw new ProblemException('validation_failed', `The body must be exactly ${row.byteSize} bytes.`);
    }
    await this.storage.put(stagingKey(id), bytes, row.mimeType);
    await this.db.update(mediaAssets).set({ status: 'uploaded' }).where(eq(mediaAssets.id, id));
  }

  async complete(user: AuthUser, id: string): Promise<UploadCompleted> {
    const row = await this.live(id);
    if (!row || row.ownerId !== user.id || (row.kind !== 'photo' && row.kind !== 'panorama_equirect')) {
      throw new ProblemException('not_found', 'No such upload.');
    }
    if (row.status === 'ready' || row.status === 'rejected') return this.result(row, null);
    if (row.status !== 'uploaded') throw new ProblemException('conflict', 'The bytes have not been uploaded yet.');

    const raw = await this.storage.get(stagingKey(id));
    if (!raw) throw new ProblemException('conflict', 'The bytes have not been uploaded yet.');
    const reason = await this.process(row, raw);
    await this.storage.delete(stagingKey(id));
    const updated = await this.live(id);
    return this.result(updated!, reason);
  }

  private async process(row: MediaAssetRow, raw: Buffer): Promise<RejectionReason | null> {
    const reject = async (reason: RejectionReason) => {
      await this.db.update(mediaAssets).set({ status: 'rejected' }).where(eq(mediaAssets.id, row.id));
      return reason;
    };
    if (raw.length !== row.byteSize) return reject('size_mismatch');
    if (row.sha256 && !createHash('sha256').update(raw).digest().equals(row.sha256)) return reject('checksum_mismatch');

    const kind = row.kind as 'photo' | 'panorama_equirect';
    let display;
    let thumb;
    try {
      display = await reencodeImage(raw, MEDIA_LIMITS[kind]);
      thumb = await reencodeImage(display.jpeg, MEDIA_LIMITS.thumbnail);
    } catch (e) {
      if (e instanceof ImageRejectedError) return reject(e.reason);
      throw e;
    }
    if (kind === 'panorama_equirect' && Math.abs(display.width / display.height - 2) > 2 * PANORAMA_ASPECT_TOLERANCE) {
      return reject('panorama_not_2_to_1');
    }
    await this.storage.put(row.storageKey, display.jpeg, 'image/jpeg');
    await this.storage.put(thumbnailKey(row.storageKey), thumb.jpeg, 'image/jpeg');
    await this.db
      .update(mediaAssets)
      .set({
        status: 'ready',
        mimeType: 'image/jpeg',
        byteSize: display.jpeg.length,
        sha256: display.sha256,
        width: display.width,
        height: display.height,
        metadataStripped: true,
        retentionUntil: null,
      })
      .where(eq(mediaAssets.id, row.id));
    return null;
  }

  private result(row: MediaAssetRow, reason: RejectionReason | null): UploadCompleted {
    const ready = row.status === 'ready';
    return {
      mediaId: row.id,
      status: ready ? 'ready' : 'rejected',
      width: ready ? row.width : null,
      height: ready ? row.height : null,
      rejectionReason: ready ? null : reason,
    };
  }

  /** Bytes for a signed read URL; the thumbnail falls back to the display version. */
  async content(id: string, q: { v: string; exp: number; sig: string }): Promise<Buffer> {
    const variant = q.v === 'thumb' ? 'thumb' : q.v === 'display' ? 'display' : null;
    if (!variant || !this.signer.verify(id, variant, q.exp, q.sig)) {
      throw new ProblemException('forbidden', 'The media URL is invalid or has expired.');
    }
    const row = await this.live(id);
    if (!row || row.status !== 'ready') throw new ProblemException('not_found', 'No such media.');
    const bytes =
      (variant === 'thumb' ? await this.storage.get(thumbnailKey(row.storageKey)) : null) ??
      (await this.storage.get(row.storageKey));
    if (!bytes) throw new ProblemException('not_found', 'No such media.');
    return bytes;
  }
}
