import { randomInt } from 'node:crypto';
import { eq } from 'drizzle-orm';
import type { AppDeps } from '../../app.js';
import {
  businesses,
  categories,
  daysOff,
  services,
  workingHours,
  type Business,
  type Category,
  type User,
} from '../../db/schema.js';
import { isUniqueViolation } from '../../lib/db-errors.js';
import { AppError, badRequest, conflict } from '../../lib/errors.js';
import { etbToSantim } from '../../lib/money.js';
import { RESERVED_SLUGS, slugify } from '../../lib/slug.js';
import { requirePhone } from '../auth/service.js';
import { findActiveCategory } from '../categories/service.js';
import { dayOffRows, defaultWeek, workingHourRows } from './hours.service.js';
import type { CreateBusinessBody, MyBusinessResponse, UpdateBusinessBody } from './schemas.js';

const SLUG_ATTEMPTS = 5;

/** Optional text: an empty string means "none". */
const blankToNull = (v: string | null | undefined): string | null =>
  v === undefined || v === null || v === '' ? null : v;

export const businessNotFound = () =>
  new AppError(404, 'BUSINESS_NOT_FOUND', 'Set up your business first.');

const randomSuffix = () =>
  Array.from({ length: 4 }, () => 'abcdefghijklmnopqrstuvwxyz0123456789'[randomInt(36)]).join('');

/** The provider's own business, in the shape the app's ProviderBusinessModel reads. */
export function toMyBusiness(b: Business, category: Category): MyBusinessResponse {
  return {
    id: b.id,
    businessName: b.name,
    categoryId: b.categoryId,
    categoryName: category.name,
    categoryNameAm: category.nameAm,
    location: b.location,
    fullAddress: b.fullAddress,
    status: b.status,
    ratingAvg: b.ratingAvg,
    ratingCount: b.ratingCount,
    openTime: b.openTime,
    closeTime: b.closeTime,
    logoUrl: b.logoUrl,
    coverUrl: b.coverUrl,
    gallery: b.gallery,
    acceptingBookings: b.acceptingBookings,
    instantBooking: b.instantBooking,
    phone: b.phone,
    description: b.description,
    slug: b.slug,
  };
}

/** A provider's own business: create once, read, edit. */
export class BusinessService {
  constructor(private readonly deps: AppDeps) {}

  private now(): Date {
    return this.deps.now?.() ?? new Date();
  }

  private async requireCategory(id: string): Promise<Category> {
    const category = await findActiveCategory(this.deps.db, id);
    if (!category) {
      throw badRequest('VALIDATION_ERROR', 'Validation failed', {
        categoryId: 'Choose one of the listed categories',
      });
    }
    return category;
  }

  /** The caller's business. Every `/providers/me/*` route starts here. */
  async getMine(owner: User): Promise<Business> {
    const [row] = await this.deps.db
      .select()
      .from(businesses)
      .where(eq(businesses.ownerId, owner.id));
    if (!row) throw businessNotFound();
    return row;
  }

  async viewMine(owner: User): Promise<MyBusinessResponse> {
    const business = await this.getMine(owner);
    const [category] = await this.deps.db
      .select()
      .from(categories)
      .where(eq(categories.id, business.categoryId));
    if (!category) throw new Error('business category missing');
    return toMyBusiness(business, category);
  }

  /**
   * Onboarding. The app runs it on every provider login, so a second call is refused with
   * BUSINESS_EXISTS and the existing business is left exactly as it was.
   */
  async create(owner: User, body: CreateBusinessBody): Promise<MyBusinessResponse> {
    const phone = requirePhone(body.phone);
    const category = await this.requireCategory(body.categoryId);
    const exists = async () =>
      (
        await this.deps.db
          .select({ id: businesses.id })
          .from(businesses)
          .where(eq(businesses.ownerId, owner.id))
      ).length > 0;
    if (await exists()) throw businessExists();

    const base = slugify(body.businessName);
    const [taken] = await this.deps.db
      .select({ id: businesses.id })
      .from(businesses)
      .where(eq(businesses.slug, base));
    let slug = taken || RESERVED_SLUGS.has(base) ? `${base}-${randomSuffix()}` : base;

    for (let attempt = 1; ; attempt++) {
      try {
        const business = await this.insert(owner, body, phone, slug);
        return toMyBusiness(business, category);
      } catch (err) {
        if (isUniqueViolation(err, 'businesses_owner_id_unique')) throw businessExists();
        if (isUniqueViolation(err, 'businesses_slug_unique') && attempt < SLUG_ATTEMPTS) {
          slug = `${base}-${randomSuffix()}`;
          continue;
        }
        throw err;
      }
    }
  }

  private insert(
    owner: User,
    body: CreateBusinessBody,
    phone: string,
    slug: string,
  ): Promise<Business> {
    const now = this.now();
    return this.deps.db.transaction(async (tx) => {
      const [business] = await tx
        .insert(businesses)
        .values({
          ownerId: owner.id,
          slug,
          name: body.businessName,
          categoryId: body.categoryId,
          phone,
          location: body.location,
          fullAddress: blankToNull(body.fullAddress),
          description: blankToNull(body.description),
          logoUrl: body.logoUrl ?? null,
          coverUrl: body.coverUrl ?? null,
          gallery: body.gallery ?? [],
          openTime: body.openTime,
          closeTime: body.closeTime,
          createdAt: now,
          updatedAt: now,
        })
        .returning();
      if (!business) throw new Error('business insert failed');

      if (body.services.length > 0) {
        await tx.insert(services).values(
          body.services.map((s) => ({
            businessId: business.id,
            name: s.name,
            description: blankToNull(s.description),
            durationMins: s.durationMins,
            priceSantim: etbToSantim(s.priceETB),
            isActive: s.isActive ?? true,
            createdAt: now,
            updatedAt: now,
          })),
        );
      }
      const week = body.workingHours?.length
        ? body.workingHours
        : defaultWeek(body.openTime, body.closeTime);
      await tx.insert(workingHours).values(workingHourRows(business.id, week));
      const offs = dayOffRows(business.id, body.daysOff);
      if (offs.length > 0) await tx.insert(daysOff).values(offs);
      return business;
    });
  }

  async updateMine(owner: User, body: UpdateBusinessBody): Promise<MyBusinessResponse> {
    const current = await this.getMine(owner);
    const openTime = body.openTime ?? current.openTime;
    const closeTime = body.closeTime ?? current.closeTime;
    if (openTime >= closeTime) {
      throw badRequest('VALIDATION_ERROR', 'Validation failed', {
        closeTime: 'Must be after opening time',
      });
    }
    if (body.categoryId !== undefined) await this.requireCategory(body.categoryId);

    const changes: Partial<typeof businesses.$inferInsert> = {
      ...(body.businessName !== undefined && { name: body.businessName }),
      ...(body.categoryId !== undefined && { categoryId: body.categoryId }),
      ...(body.phone !== undefined && { phone: requirePhone(body.phone) }),
      ...(body.location !== undefined && { location: body.location }),
      ...(body.fullAddress !== undefined && { fullAddress: blankToNull(body.fullAddress) }),
      ...(body.description !== undefined && { description: blankToNull(body.description) }),
      ...(body.logoUrl !== undefined && { logoUrl: body.logoUrl }),
      ...(body.coverUrl !== undefined && { coverUrl: body.coverUrl }),
      ...(body.gallery !== undefined && { gallery: body.gallery }),
      ...(body.openTime !== undefined && { openTime: body.openTime }),
      ...(body.closeTime !== undefined && { closeTime: body.closeTime }),
      ...(body.instantBooking !== undefined && { instantBooking: body.instantBooking }),
      ...(body.acceptingBookings !== undefined && { acceptingBookings: body.acceptingBookings }),
    };
    if (Object.keys(changes).length > 0) {
      await this.deps.db
        .update(businesses)
        .set({ ...changes, updatedAt: this.now() })
        .where(eq(businesses.id, current.id));
    }
    return this.viewMine(owner);
  }
}

const businessExists = () =>
  conflict('BUSINESS_EXISTS', 'You already have a business. Edit it from your profile.');
