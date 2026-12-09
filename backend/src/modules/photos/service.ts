import { eq } from 'drizzle-orm';
import type { MultipartFile } from '@fastify/multipart';
import type { AppDeps } from '../../app.js';
import { businesses, users, type User } from '../../db/schema.js';
import { badRequest, conflict, notFound } from '../../lib/errors.js';
import {
  AVATAR_MAX_SIDE,
  BUSINESS_PHOTO_MAX_SIDE,
  processPhoto,
} from '../../lib/photos/process.js';
import { keyOf, photoPath, type PhotoStore } from '../../lib/photos/store.js';
import { toApiUser } from '../auth/service.js';
import { BusinessService, businessNotFound } from '../providers/business.service.js';

export const GALLERY_MAX = 8;

/** The uploaded file's bytes; the size limit is enforced while reading. */
export async function readUpload(file: MultipartFile | undefined): Promise<Buffer> {
  if (!file) throw badRequest('NO_FILE', 'Choose a photo to upload.');
  return file.toBuffer();
}

export class PhotoService {
  private readonly businessesService: BusinessService;

  constructor(
    private readonly deps: AppDeps,
    private readonly store: PhotoStore,
  ) {
    this.businessesService = new BusinessService(deps);
  }

  /** Saves a processed photo; returns its public path. */
  private async store_(bytes: Buffer, maxSide: number): Promise<string> {
    return photoPath(await this.store.save(await processPhoto(bytes, maxSide)));
  }

  private async drop(path: string | null): Promise<void> {
    const key = keyOf(path);
    if (key) await this.store.remove(key);
  }

  async setUserPhoto(user: User, bytes: Buffer) {
    const path = await this.store_(bytes, AVATAR_MAX_SIDE);
    const [updated] = await this.deps.db
      .update(users)
      .set({ photoUrl: path, updatedAt: new Date() })
      .where(eq(users.id, user.id))
      .returning();
    if (!updated) throw notFound('User not found');
    await this.drop(user.photoUrl);
    return { user: toApiUser(updated) };
  }

  async clearUserPhoto(user: User) {
    const [updated] = await this.deps.db
      .update(users)
      .set({ photoUrl: null, updatedAt: new Date() })
      .where(eq(users.id, user.id))
      .returning();
    if (!updated) throw notFound('User not found');
    await this.drop(user.photoUrl);
    return { user: toApiUser(updated) };
  }

  async setCover(owner: User, bytes: Buffer) {
    const business = await this.businessesService.getMine(owner);
    const path = await this.store_(bytes, BUSINESS_PHOTO_MAX_SIDE);
    await this.deps.db
      .update(businesses)
      .set({ coverUrl: path })
      .where(eq(businesses.id, business.id));
    await this.drop(business.coverUrl);
    return this.businessesService.viewMine(owner);
  }

  async addToGallery(owner: User, bytes: Buffer) {
    const path = await this.store_(bytes, BUSINESS_PHOTO_MAX_SIDE);
    try {
      await this.deps.db.transaction(async (tx) => {
        // Lock the row so two uploads at once can't both squeeze past the limit.
        const [business] = await tx
          .select()
          .from(businesses)
          .where(eq(businesses.ownerId, owner.id))
          .for('update');
        if (!business) throw businessNotFound();
        if (business.gallery.length >= GALLERY_MAX) {
          throw conflict('GALLERY_FULL', `You can show up to ${String(GALLERY_MAX)} photos.`);
        }
        await tx
          .update(businesses)
          .set({ gallery: [...business.gallery, path] })
          .where(eq(businesses.id, business.id));
      });
    } catch (err) {
      await this.drop(path); // the photo was saved but never listed
      throw err;
    }
    return this.businessesService.viewMine(owner);
  }

  async removeFromGallery(owner: User, key: string) {
    const business = await this.businessesService.getMine(owner);
    const path = photoPath(key);
    if (!business.gallery.includes(path)) throw notFound('Photo not found');
    await this.deps.db
      .update(businesses)
      .set({ gallery: business.gallery.filter((p) => p !== path) })
      .where(eq(businesses.id, business.id));
    await this.drop(path);
    return this.businessesService.viewMine(owner);
  }
}
