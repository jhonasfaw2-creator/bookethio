import { randomBytes } from 'node:crypto';
import { mkdir, readFile, rm, writeFile } from 'node:fs/promises';
import { join } from 'node:path';

/** Where photos live. Disk today; cloud storage can replace it once hosting is chosen. */
export interface PhotoStore {
  /** Saves the bytes under a new random name and returns that name. */
  save(bytes: Buffer): Promise<string>;
  /** The bytes, or null if there is no such photo. */
  read(key: string): Promise<Buffer | null>;
  remove(key: string): Promise<void>;
}

/** Random names only (OWASP: the app generates the file name), so nothing else can be read. */
const KEY = /^[a-f0-9]{32}\.webp$/;
export const isPhotoKey = (key: string): boolean => KEY.test(key);

export const PHOTO_PREFIX = '/uploads/';
export const photoPath = (key: string): string => `${PHOTO_PREFIX}${key}`;

/** The key inside a stored path like "/uploads/abc.webp", if it is one of ours. */
export function keyOf(path: string | null): string | null {
  if (!path?.startsWith(PHOTO_PREFIX)) return null;
  const key = path.slice(PHOTO_PREFIX.length);
  return isPhotoKey(key) ? key : null;
}

export class DiskPhotoStore implements PhotoStore {
  constructor(private readonly dir: string) {}

  async save(bytes: Buffer): Promise<string> {
    await mkdir(this.dir, { recursive: true });
    const key = `${randomBytes(16).toString('hex')}.webp`;
    await writeFile(join(this.dir, key), bytes, { flag: 'wx' });
    return key;
  }

  async read(key: string): Promise<Buffer | null> {
    if (!isPhotoKey(key)) return null;
    try {
      return await readFile(join(this.dir, key));
    } catch {
      return null;
    }
  }

  async remove(key: string): Promise<void> {
    if (!isPhotoKey(key)) return;
    await rm(join(this.dir, key), { force: true });
  }
}
