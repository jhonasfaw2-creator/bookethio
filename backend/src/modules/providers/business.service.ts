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
import { etbToSantim, santimToEtb } from '../../lib/money.js';
import { RESERVED_SLUGS, slugify } from '../../lib/slug.js';
import { requirePhone } from '../auth/service.js';
import { findActiveCategory } from '../categories/service.js';
import {
  dayOffRows,
  defaultWeek,
  weekHours,
  workingHourRows,
  type HourSpan,
} from './hours.service.js';
import type {
  CreateBusinessBody,
  DepositSetting,
  MyBusinessResponse,
  UpdateBusinessBody,
} from './schemas.js';

const SLUG_ATTEMPTS = 5;

/** Optional text: an empty string means "none". */
const blankToNull = (v: string | null | undefined): string | null =>
  v === undefined || v === null || v === '' ? null : v;

export const businessNotFound = () =>
  new AppError(404, 'BUSINESS_NOT_FOUND', 'Set up your business first.');

const randomSuffix = () =>
  Array.from({ length: 4 }, () => 'abcdefghijklmnopqrstuvwxyz0123456789'[randomInt(36)]).join('');

/** The provider's own business, in the shape the app's ProviderBusinessModel reads. */
export function toMyBusiness(
  b: Business,
  category: Category,
  hours: HourSpan,
  shareBase?: string,
): MyBusinessResponse {
  return {
    id: b.id,
    businessName: b.name,
    categoryId: b.categoryId,
    categoryName: displayCategory(b, category.name),
    categoryNameAm: b.customCategory ?? category.nameAm,
    customCategory: b.customCategory,
    location: b.location,
    fullAddress: b.fullAddress,
    coords:
      b.latitude !== null && b.longitude !== null ? { lat: b.latitude, lng: b.longitude } : null,
    status: b.status,
    ratingAvg: b.ratingAvg,
    ratingCount: b.ratingCount,
    openTime: hours.openTime,
    closeTime: hours.closeTime,
    logoUrl: b.logoUrl,
    coverUrl: b.coverUrl,
    gallery: b.gallery,
    acceptingBookings: b.acceptingBookings,
    capacity: b.capacity,
    instantBooking: b.instantBooking,
    phone: b.phone,
    description: b.description,
    cancellationPolicy: b.cancellationPolicy,
    slug: b.slug,
    shareUrl: shareBase ? `${shareBase}/b/${b.slug}` : null,
    deposit: depositSettingOf(b),
    cancelWindowHours: b.cancelWindowHours,
    loyalty:
      b.loyaltyEvery !== null && b.loyaltyReward !== null
        ? { every: b.loyaltyEvery, reward: b.loyaltyReward }
        : null,
    comeBackWeeks: b.comeBackWeeks,
    homeFeeETB: santimToEtb(b.homeFeeSantim),
  };
}

export const OTHER_CATEGORY = 'other';

/** What customers read as the kind of business: its own words with "other". */
export function displayCategory(b: Pick<Business, 'customCategory'>, categoryName: string): string {
  return b.customCategory ?? categoryName;
}

/**
 * The custom name to store with [categoryId]: required with "other", none with any other
 * category. [kept] is the name already stored, used when an edit doesn't send a new one.
 */
function customCategoryFor(
  categoryId: string,
  given: string | null | undefined,
  kept: string | null = null,
): string | null {
  if (categoryId !== OTHER_CATEGORY) return null;
  const name = blankToNull(given) ?? kept;
  if (name === null || name.length < 2) {
    throw badRequest('VALIDATION_ERROR', 'Validation failed', {
      customCategory: 'Say what your business does',
    });
  }
  return name;
}

/** The stored deposit setting, as the API shows it. */
export function depositSettingOf(b: Business): DepositSetting {
  switch (b.depositType) {
    case 'PERCENT':
      return { type: 'PERCENT', percent: b.depositValue };
    case 'FIXED':
      return { type: 'FIXED', amountETB: santimToEtb(b.depositValue) };
    case 'FULL':
      return { type: 'FULL' };
  }
}

const depositColumns = (d: DepositSetting) =>
  d.type === 'PERCENT'
    ? { depositType: d.type, depositValue: d.percent }
    : d.type === 'FIXED'
      ? { depositType: d.type, depositValue: etbToSantim(d.amountETB) }
      : { depositType: d.type, depositValue: 0 };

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
    return toMyBusiness(
      business,
      category,
      await weekHours(this.deps.db, business.id),
      this.deps.config.payments.publicBaseUrl,
    );
  }

  /**
   * Onboarding. The app runs it on every provider login, so a second call is refused with
   * BUSINESS_EXISTS and the existing business is left exactly as it was.
   */
  async create(owner: User, body: CreateBusinessBody): Promise<MyBusinessResponse> {
    const phone = requirePhone(body.phone);
    const category = await this.requireCategory(body.categoryId);
    const customCategory = customCategoryFor(body.categoryId, body.customCategory);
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
        const business = await this.insert(owner, body, phone, slug, customCategory);
        return toMyBusiness(
          business,
          category,
          await weekHours(this.deps.db, business.id),
          this.deps.config.payments.publicBaseUrl,
        );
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
    customCategory: string | null,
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
          customCategory,
          phone,
          location: body.location,
          fullAddress: blankToNull(body.fullAddress),
          latitude: body.coords?.lat ?? null,
          longitude: body.coords?.lng ?? null,
          description: blankToNull(body.description),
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
            isPremium: s.isPremium ?? false,
            included: s.included ?? [],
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
    if (body.categoryId !== undefined) await this.requireCategory(body.categoryId);
    // Only an edit that touches the category or its custom name can change the custom name.
    const customCategory =
      body.categoryId === undefined && body.customCategory === undefined
        ? undefined
        : customCategoryFor(
            body.categoryId ?? current.categoryId,
            body.customCategory,
            current.customCategory,
          );

    const changes: Partial<typeof businesses.$inferInsert> = {
      ...(body.businessName !== undefined && { name: body.businessName }),
      ...(body.categoryId !== undefined && { categoryId: body.categoryId }),
      ...(customCategory !== undefined && { customCategory }),
      ...(body.phone !== undefined && { phone: requirePhone(body.phone) }),
      ...(body.location !== undefined && { location: body.location }),
      ...(body.fullAddress !== undefined && { fullAddress: blankToNull(body.fullAddress) }),
      ...(body.coords !== undefined && {
        latitude: body.coords?.lat ?? null,
        longitude: body.coords?.lng ?? null,
      }),
      ...(body.description !== undefined && { description: blankToNull(body.description) }),
      ...(body.cancellationPolicy !== undefined && {
        cancellationPolicy: blankToNull(body.cancellationPolicy),
      }),
      ...(body.instantBooking !== undefined && { instantBooking: body.instantBooking }),
      ...(body.acceptingBookings !== undefined && { acceptingBookings: body.acceptingBookings }),
      ...(body.capacity !== undefined && { capacity: body.capacity }),
      ...(body.deposit !== undefined && depositColumns(body.deposit)),
      ...(body.cancelWindowHours !== undefined && { cancelWindowHours: body.cancelWindowHours }),
      ...(body.loyalty !== undefined && {
        loyaltyEvery: body.loyalty?.every ?? null,
        loyaltyReward: body.loyalty?.reward ?? null,
      }),
      ...(body.comeBackWeeks !== undefined && { comeBackWeeks: body.comeBackWeeks }),
      ...(body.homeFeeETB !== undefined && { homeFeeSantim: body.homeFeeETB * 100 }),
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
