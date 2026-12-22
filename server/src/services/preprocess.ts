import sharp from 'sharp';
import { AppError } from '../errors.js';

export async function preprocess(input: Buffer): Promise<Buffer> {
  try {
    return await sharp(input)
      .rotate()                                   // fix phone orientation (EXIF)
      .resize({ width: 1600, withoutEnlargement: true })
      .grayscale()
      .normalize()                                // contrast normalisation
      .sharpen()
      .jpeg({ quality: 85 })
      .toBuffer();
  } catch {
    throw new AppError(400, 'That file is not a readable image');
  }
}
