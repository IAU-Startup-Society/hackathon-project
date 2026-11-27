/**
 * Short-lived signed URLs for media (07 §4.8: media are read only through URLs embedded in detail
 * responses; uploads go to a URL bound to the declared size and type). With the local storage
 * driver the API itself is the "object store": these URLs point at /v1/media/… routes that check
 * the HMAC instead of a bearer token. An S3/R2 adapter would return the bucket's presigned URLs.
 *
 * URLs are path-absolute and RELATIVE to the API base URL (clients resolve them against it), so
 * they work the same behind the ngrok tunnel and on localhost.
 */
import { createHmac, hkdfSync, timingSafeEqual } from 'node:crypto';
import { Inject, Injectable } from '@nestjs/common';
import { APP_CONFIG, type AppConfig } from '../config/config.js';

export type MediaUrlPurpose = 'display' | 'thumb' | 'upload';

/** Read URLs (tour detail) live 15 minutes; upload URLs 10 minutes (07 §4.8). */
export const READ_URL_TTL_S = 15 * 60;
export const UPLOAD_URL_TTL_S = 10 * 60;

@Injectable()
export class MediaUrlSigner {
  private readonly key: Buffer;

  constructor(@Inject(APP_CONFIG) config: AppConfig) {
    // Separate key derived from the server secret, so a media signature can never be a token.
    this.key = Buffer.from(hkdfSync('sha256', config.JWT_ACCESS_SECRET, 'accesslens', 'media-url-v1', 32));
  }

  private mac(mediaId: string, purpose: MediaUrlPurpose, exp: number, extra: string): string {
    return createHmac('sha256', this.key).update(`${mediaId}\n${purpose}\n${exp}\n${extra}`).digest('base64url');
  }

  /** `/v1/media/{id}/content?v=display|thumb&exp=&sig=` */
  readUrl(mediaId: string, variant: 'display' | 'thumb', now = Date.now()): { url: string; expiresAt: Date } {
    const exp = Math.floor(now / 1000) + READ_URL_TTL_S;
    const sig = this.mac(mediaId, variant, exp, '');
    return { url: `/v1/media/${mediaId}/content?v=${variant}&exp=${exp}&sig=${sig}`, expiresAt: new Date(exp * 1000) };
  }

  /** `/v1/media/uploads/{id}?exp=&sig=`, bound to the declared byte size and content type. */
  uploadUrl(mediaId: string, byteSize: number, mimeType: string, now = Date.now()): { url: string; expiresAt: Date } {
    const exp = Math.floor(now / 1000) + UPLOAD_URL_TTL_S;
    const sig = this.mac(mediaId, 'upload', exp, `${byteSize}\n${mimeType}`);
    return { url: `/v1/media/uploads/${mediaId}?exp=${exp}&sig=${sig}`, expiresAt: new Date(exp * 1000) };
  }

  verify(
    mediaId: string,
    purpose: MediaUrlPurpose,
    exp: number,
    sig: string,
    bound: { byteSize: number; mimeType: string } | null = null,
    now = Date.now(),
  ): boolean {
    if (!Number.isInteger(exp) || exp < Math.floor(now / 1000)) return false;
    const expected = Buffer.from(this.mac(mediaId, purpose, exp, bound ? `${bound.byteSize}\n${bound.mimeType}` : ''));
    const given = Buffer.from(sig);
    return given.length === expected.length && timingSafeEqual(given, expected);
  }
}

/** Storage key of the 512 px thumbnail next to the display image (`…/abc.jpg` → `…/abc-thumb.jpg`). */
export function thumbnailKey(storageKey: string): string {
  return storageKey.replace(/\.jpg$/, '') + '-thumb.jpg';
}

/** Staging key for raw (not yet re-encoded) upload bytes; never served. */
export function stagingKey(mediaId: string): string {
  return `uploads/raw/${mediaId}`;
}
