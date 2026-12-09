import sharp from 'sharp';
import { badRequest } from '../errors.js';

/**
 * Re-encodes an upload as WebP. Decoding it is the real type check (OWASP: don't trust the
 * name or Content-Type), and the new file carries no EXIF data, so no GPS position or phone
 * model leaks. Sizes are cut for Ethiopian mobile data.
 */
export async function processPhoto(input: Buffer, maxSide: number): Promise<Buffer> {
  try {
    return await sharp(input, { limitInputPixels: 50_000_000 })
      .rotate() // apply the camera's orientation before the EXIF data is dropped
      .resize({ width: maxSide, height: maxSide, fit: 'inside', withoutEnlargement: true })
      .webp({ quality: 80 })
      .toBuffer();
  } catch {
    throw badRequest('INVALID_IMAGE', 'That file is not a photo we can use. Try a JPEG or PNG.');
  }
}

export const AVATAR_MAX_SIDE = 512;
export const BUSINESS_PHOTO_MAX_SIDE = 1600;
