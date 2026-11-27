import sharp from 'sharp';

/** A real JPEG carrying EXIF (camera make; GPS tags in IFD3, libvips' name for the GPS IFD) and an orientation tag. */
export async function jpegWithMetadata(width: number, height: number, orientation = 1): Promise<Buffer> {
  return sharp({ create: { width, height, channels: 3, background: { r: 200, g: 60, b: 40 } } })
    .withMetadata({ orientation })
    .withExif({ IFD0: { Make: 'SecretCam', Model: 'X1' }, IFD3: { GPSLatitudeRef: 'N', GPSLongitudeRef: 'E' } })
    .jpeg({ quality: 90 })
    .toBuffer();
}
