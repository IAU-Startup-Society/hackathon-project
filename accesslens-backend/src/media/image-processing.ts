/**
 * Image hygiene for every stored image (07 §3.3, 09 §6.5, 10 §6): the type is decided by magic
 * bytes, never by name or header; every image is decoded and RE-ENCODED with sharp, which applies
 * the EXIF orientation (autoOrient) and writes no metadata (EXIF, GPS, XMP, IPTC, ICC are all
 * dropped — sharp keeps metadata only when asked with keepMetadata/withMetadata, which we never do).
 */
import { createHash } from 'node:crypto';
import sharp, { type Metadata } from 'sharp';

export type SniffedImageType = 'image/jpeg' | 'image/png' | 'image/heic';

/** Magic-byte sniffing. Returns null for anything that is not a supported image container. */
export function sniffImageType(buf: Buffer): SniffedImageType | null {
  if (buf.length >= 3 && buf[0] === 0xff && buf[1] === 0xd8 && buf[2] === 0xff) return 'image/jpeg';
  if (
    buf.length >= 8 &&
    buf.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))
  ) {
    return 'image/png';
  }
  if (buf.length >= 12 && buf.subarray(4, 8).toString('latin1') === 'ftyp') {
    const brand = buf.subarray(8, 12).toString('latin1');
    if (['heic', 'heix', 'hevc', 'hevx', 'mif1', 'msf1'].includes(brand)) return 'image/heic';
  }
  return null;
}

export interface ImageLimits {
  /** Maximum decoded pixel count (width × height); larger inputs are refused before full decode. */
  maxInputPixels: number;
  /** Output long edge; the image is shrunk to fit, never enlarged. */
  maxLongEdge: number;
  /** JPEG quality 1–100. */
  quality: number;
}

export interface ProcessedImage {
  jpeg: Buffer;
  width: number;
  height: number;
  sha256: Buffer;
}

export class ImageRejectedError extends Error {
  override name = 'ImageRejectedError';
  constructor(
    readonly reason: 'unsupported_type' | 'too_many_pixels' | 'undecodable',
    message: string,
  ) {
    super(message);
  }
}

/**
 * Decode → autoOrient → shrink to fit → JPEG without metadata. HEIC is sniffed but refused: the
 * prebuilt libvips in sharp decodes AVIF-based HEIF only, not the HEVC that iPhone cameras write,
 * so clients must send JPEG/PNG (the app always does).
 */
export async function reencodeImage(input: Buffer, limits: ImageLimits): Promise<ProcessedImage> {
  const type = sniffImageType(input);
  if (type !== 'image/jpeg' && type !== 'image/png') {
    throw new ImageRejectedError('unsupported_type', 'Only JPEG and PNG images are accepted.');
  }
  let meta: Metadata;
  try {
    meta = await sharp(input, { limitInputPixels: false }).metadata();
  } catch {
    throw new ImageRejectedError('undecodable', 'The image could not be read.');
  }
  if (!meta.width || !meta.height) throw new ImageRejectedError('undecodable', 'The image has no size.');
  if (meta.width * meta.height > limits.maxInputPixels) {
    throw new ImageRejectedError('too_many_pixels', `The image has more than ${limits.maxInputPixels} pixels.`);
  }
  try {
    const { data, info } = await sharp(input, { limitInputPixels: limits.maxInputPixels, failOn: 'error' })
      .autoOrient()
      .resize({
        width: limits.maxLongEdge,
        height: limits.maxLongEdge,
        fit: 'inside',
        withoutEnlargement: true,
      })
      .toColourspace('srgb')
      .jpeg({ quality: limits.quality, mozjpeg: true })
      .toBuffer({ resolveWithObject: true });
    return {
      jpeg: data,
      width: info.width,
      height: info.height,
      sha256: createHash('sha256').update(data).digest(),
    };
  } catch {
    throw new ImageRejectedError('undecodable', 'The image could not be decoded.');
  }
}

/** Upright size after applying the EXIF orientation, without decoding pixels. */
export async function orientedSize(input: Buffer): Promise<{ width: number; height: number } | null> {
  try {
    const m = await sharp(input, { limitInputPixels: false }).metadata();
    if (!m.width || !m.height) return null;
    return m.autoOrient ? { width: m.autoOrient.width, height: m.autoOrient.height } : { width: m.width, height: m.height };
  } catch {
    return null;
  }
}
