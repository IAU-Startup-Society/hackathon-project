/**
 * Private media pipeline (P02-T02): sniff → limits → sharp re-encode (autoOrient, no metadata) →
 * opaque storage key → private object in StorageService → `media_assets` row (status ready,
 * metadata_stripped = true, redaction pending). Nothing here makes media public: that happens only
 * through publication, and the `public_media_is_clean` constraint guards it (06 §5).
 *
 * Phase 04 builds presigned uploads (`media/uploads*`) on top of `storeImage` / `MEDIA_LIMITS`.
 */
import { randomBytes } from 'node:crypto';
import { Inject, Injectable } from '@nestjs/common';
import type { MediaKind } from '@accesslens/contracts';
import { and, eq, isNull } from 'drizzle-orm';
import { uuidv7 } from '../common/ids.js';
import { ProblemException, ValidationProblemException } from '../common/problem/problem.js';
import { type Database, DRIZZLE } from '../db/database.js';
import { mediaAssets } from '../db/schema-lens.js';
import { STORAGE_SERVICE, type StorageService } from '../storage/storage.service.js';
import { ImageRejectedError, type ImageLimits, reencodeImage } from './image-processing.js';

export type ImageMediaKind = Extract<MediaKind, 'keyframe' | 'photo' | 'panorama_equirect' | 'thumbnail'>;

/** Byte and pixel limits per kind (07 §3.3, 09 §6.5). Output is always JPEG. */
export const MEDIA_LIMITS: Record<ImageMediaKind, ImageLimits & { maxBytes: number }> = {
  // Keyframes arrive upright and ≤ 2048 px; re-encoding keeps their size so region hints stay valid.
  keyframe: { maxBytes: 1_500_000, maxInputPixels: 2048 * 2048, maxLongEdge: 2048, quality: 82 },
  photo: { maxBytes: 10_000_000, maxInputPixels: 48_000_000, maxLongEdge: 2048, quality: 82 },
  panorama_equirect: { maxBytes: 25_000_000, maxInputPixels: 64_000_000, maxLongEdge: 4096, quality: 85 },
  thumbnail: { maxBytes: 10_000_000, maxInputPixels: 48_000_000, maxLongEdge: 512, quality: 75 },
};

export type MediaAssetRow = typeof mediaAssets.$inferSelect;

export interface StoreImageInput {
  ownerId: string;
  kind: ImageMediaKind;
  bytes: Buffer;
  placeId?: string | null;
  capturedAt?: Date | null;
  retentionUntil?: Date | null;
  isFixture?: boolean;
  /** Reject unless the re-encoded (upright) image has exactly this size (keyframes: region hints). */
  expectSize?: { width: number; height: number };
}

export interface StoredImage {
  asset: MediaAssetRow;
  /** The re-encoded, metadata-free JPEG that was stored (what the AI provider sees). */
  jpeg: Buffer;
}

/** Opaque, unguessable key; never derived from user input (06 §4.4). */
export function newStorageKey(kind: MediaKind): string {
  return `media/${kind}/${randomBytes(16).toString('hex')}.jpg`;
}

@Injectable()
export class MediaService {
  constructor(
    @Inject(DRIZZLE) private readonly db: Database,
    @Inject(STORAGE_SERVICE) private readonly storage: StorageService,
  ) {}

  async storeImage(input: StoreImageInput): Promise<StoredImage> {
    const limits = MEDIA_LIMITS[input.kind];
    if (input.bytes.length > limits.maxBytes) {
      throw new ProblemException('payload_too_large', `The image must be at most ${limits.maxBytes} bytes.`);
    }
    let processed;
    try {
      processed = await reencodeImage(input.bytes, limits);
    } catch (e) {
      if (e instanceof ImageRejectedError) {
        throw e.reason === 'too_many_pixels'
          ? new ProblemException('payload_too_large', e.message)
          : new ProblemException('unsupported_media_type', e.message);
      }
      throw e;
    }
    if (input.expectSize && (processed.width !== input.expectSize.width || processed.height !== input.expectSize.height)) {
      throw new ValidationProblemException([
        {
          pointer: '/body/meta/imageWidth',
          message: `does not match the upright image (${processed.width}×${processed.height})`,
        },
      ]);
    }

    const id = uuidv7();
    const storageKey = newStorageKey(input.kind);
    await this.storage.put(storageKey, processed.jpeg, 'image/jpeg');
    try {
      const [asset] = await this.db
        .insert(mediaAssets)
        .values({
          id,
          ownerId: input.ownerId,
          kind: input.kind,
          storageKey,
          mimeType: 'image/jpeg',
          byteSize: processed.jpeg.length,
          width: processed.width,
          height: processed.height,
          sha256: processed.sha256,
          status: 'ready',
          visibility: 'private',
          metadataStripped: true,
          redactionStatus: 'pending',
          capturedAt: input.capturedAt ?? null,
          placeId: input.placeId ?? null,
          retentionUntil: input.retentionUntil ?? null,
          isFixture: input.isFixture ?? false,
        })
        .returning();
      return { asset: asset!, jpeg: processed.jpeg };
    } catch (e) {
      await this.storage.delete(storageKey).catch(() => undefined);
      throw e;
    }
  }

  /** Owner-only read of a live asset; others get null (→ 404, no existence leak). */
  async findOwned(id: string, ownerId: string): Promise<MediaAssetRow | null> {
    const [row] = await this.db
      .select()
      .from(mediaAssets)
      .where(and(eq(mediaAssets.id, id), eq(mediaAssets.ownerId, ownerId), isNull(mediaAssets.deletedAt)))
      .limit(1);
    return row ?? null;
  }

  async readBytes(asset: Pick<MediaAssetRow, 'storageKey'>): Promise<Buffer | null> {
    return this.storage.get(asset.storageKey);
  }

  /** Deletes the stored object now and marks the row deleted (rows stay for referential integrity). */
  async delete(asset: Pick<MediaAssetRow, 'id' | 'storageKey'>): Promise<void> {
    await this.storage.delete(asset.storageKey);
    await this.db
      .update(mediaAssets)
      .set({ status: 'deleted', deletedAt: new Date(), visibility: 'private' })
      .where(eq(mediaAssets.id, asset.id));
  }
}
