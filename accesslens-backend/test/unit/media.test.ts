import sharp from 'sharp';
import { describe, expect, it } from 'vitest';
import { ImageRejectedError, orientedSize, reencodeImage, sniffImageType } from '../../src/media/image-processing.js';
import { MEDIA_LIMITS } from '../../src/media/media.service.js';
import { jpegWithMetadata } from '../media-fixtures.js';

describe('sniffImageType', () => {
  it('recognises JPEG, PNG and HEIC by magic bytes only', async () => {
    expect(sniffImageType(await jpegWithMetadata(8, 8))).toBe('image/jpeg');
    const png = await sharp({ create: { width: 4, height: 4, channels: 3, background: 'blue' } }).png().toBuffer();
    expect(sniffImageType(png)).toBe('image/png');
    const heic = Buffer.concat([Buffer.from([0, 0, 0, 0x18]), Buffer.from('ftypheic'), Buffer.alloc(16)]);
    expect(sniffImageType(heic)).toBe('image/heic');
    expect(sniffImageType(Buffer.from('GIF89a........'))).toBeNull();
    expect(sniffImageType(Buffer.from('<svg xmlns="http://www.w3.org/2000/svg"/>'))).toBeNull();
    expect(sniffImageType(Buffer.alloc(0))).toBeNull();
  });
});

describe('reencodeImage', () => {
  it('strips EXIF and GPS metadata', async () => {
    const input = await jpegWithMetadata(64, 48);
    expect(input.includes(Buffer.from('SecretCam'))).toBe(true);
    const out = await reencodeImage(input, MEDIA_LIMITS.keyframe);
    const meta = await sharp(out.jpeg).metadata();
    expect(meta.exif).toBeUndefined();
    expect(meta.xmp).toBeUndefined();
    expect(meta.iptc).toBeUndefined();
    expect(meta.icc).toBeUndefined();
    expect(meta.orientation).toBeUndefined();
    expect(out.jpeg.includes(Buffer.from('SecretCam'))).toBe(false);
    expect(sniffImageType(out.jpeg)).toBe('image/jpeg');
    expect(out.sha256).toHaveLength(32);
  });

  it('applies the EXIF orientation (autoOrient) so the stored image is upright', async () => {
    const input = await jpegWithMetadata(60, 20, 6); // 90° CW tag
    expect(await orientedSize(input)).toEqual({ width: 20, height: 60 });
    const out = await reencodeImage(input, MEDIA_LIMITS.keyframe);
    expect([out.width, out.height]).toEqual([20, 60]);
  });

  it('keeps keyframe size (≤ 2048) and shrinks photos/thumbnails to fit, never enlarging', async () => {
    const input = await jpegWithMetadata(1440, 1920);
    const kf = await reencodeImage(input, MEDIA_LIMITS.keyframe);
    expect([kf.width, kf.height]).toEqual([1440, 1920]);
    const thumb = await reencodeImage(input, MEDIA_LIMITS.thumbnail);
    expect([thumb.width, thumb.height]).toEqual([384, 512]);
    const small = await reencodeImage(await jpegWithMetadata(30, 10), MEDIA_LIMITS.photo);
    expect([small.width, small.height]).toEqual([30, 10]);
  });

  it('re-encodes PNG to JPEG', async () => {
    const png = await sharp({ create: { width: 10, height: 10, channels: 4, background: { r: 0, g: 0, b: 0, alpha: 0.5 } } })
      .png()
      .toBuffer();
    const out = await reencodeImage(png, MEDIA_LIMITS.photo);
    expect(sniffImageType(out.jpeg)).toBe('image/jpeg');
  });

  it('refuses unsupported types, HEIC, truncated files and too many pixels', async () => {
    const reject = (buf: Buffer, limits = MEDIA_LIMITS.keyframe) =>
      reencodeImage(buf, limits).then(
        () => null,
        (e: unknown) => (e instanceof ImageRejectedError ? e.reason : 'other'),
      );
    expect(await reject(Buffer.from('not an image at all'))).toBe('unsupported_type');
    const heic = Buffer.concat([Buffer.from([0, 0, 0, 0x18]), Buffer.from('ftypheic'), Buffer.alloc(16)]);
    expect(await reject(heic)).toBe('unsupported_type');
    const jpeg = await jpegWithMetadata(64, 64);
    expect(await reject(jpeg.subarray(0, 40))).toBe('undecodable');
    expect(await reject(await jpegWithMetadata(2100, 2100))).toBe('too_many_pixels');
  });
});
