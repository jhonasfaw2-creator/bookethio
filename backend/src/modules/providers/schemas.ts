import { z } from 'zod';
import { hhmmToMinutes } from '../../lib/clock-time.js';

// ── Pieces ───────────────────────────────────────────────────────────────────

const hhmm = z.string().refine((v) => hhmmToMinutes(v) !== null, 'Use HH:mm, e.g. 08:30');
const mins = (v: string) => hhmmToMinutes(v) ?? 0;

const isCalendarDate = (v: string) => {
  const d = new Date(`${v}T00:00:00Z`);
  return !Number.isNaN(d.getTime()) && d.toISOString().startsWith(v);
};

const optionalText = (max: number) => z.string().trim().max(max).nullable().optional();

/** One weekday's hours, as the app sends them; breaks are both-or-neither, inside opening hours. */
export const workingHourInput = z
  .object({
    dayOfWeek: z.number().int().min(0).max(6),
    openTime: hhmm,
    closeTime: hhmm,
    breakStart: hhmm.nullable().optional(),
    breakEnd: hhmm.nullable().optional(),
  })
  .superRefine((d, ctx) => {
    if (mins(d.openTime) >= mins(d.closeTime)) {
      ctx.addIssue({ code: 'custom', path: ['closeTime'], message: 'Must be after opening time' });
    }
    const start = d.breakStart ?? null;
    const end = d.breakEnd ?? null;
    if ((start === null) !== (end === null)) {
      ctx.addIssue({
        code: 'custom',
        path: [start === null ? 'breakStart' : 'breakEnd'],
        message: 'A break needs both a start and an end',
      });
    } else if (start !== null && end !== null) {
      const ok =
        mins(start) >= mins(d.openTime) &&
        mins(start) < mins(end) &&
        mins(end) <= mins(d.closeTime);
      if (!ok) {
        ctx.addIssue({
          code: 'custom',
          path: ['breakStart'],
          message: 'The break must fit inside opening hours',
        });
      }
    }
  });
export type WorkingHourInput = z.infer<typeof workingHourInput>;

export const workingHoursInput = z
  .array(workingHourInput)
  .max(7)
  .superRefine((days, ctx) => {
    const seen = new Set<number>();
    days.forEach((d, i) => {
      if (seen.has(d.dayOfWeek)) {
        ctx.addIssue({ code: 'custom', path: [i, 'dayOfWeek'], message: 'Each day only once' });
      }
      seen.add(d.dayOfWeek);
    });
  });

export const dayOffInput = z.object({
  date: z.string().refine(isCalendarDate, 'Use a real date as YYYY-MM-DD'),
  reason: optionalText(100),
});
export type DayOffInput = z.infer<typeof dayOffInput>;

export const serviceInput = z.object({
  name: z.string().trim().min(1, 'Name is required').max(80),
  durationMins: z.number().int().min(5).max(480),
  priceETB: z.number().min(0).max(1_000_000),
  description: optionalText(500),
  isActive: z.boolean().optional(),
  /** Shown on its own dark card, with what it includes. */
  isPremium: z.boolean().optional(),
  included: z.array(z.string().trim().min(1).max(60)).max(10).optional(),
  /** Also done at the customer's place (home visit). */
  atHome: z.boolean().optional(),
});
export type ServiceInput = z.infer<typeof serviceInput>;

// ── Business ─────────────────────────────────────────────────────────────────

// Photos are not here: they change only through the upload routes (modules/photos), so a
// request can't point a business at someone else's file.
const businessFields = {
  businessName: z.string().trim().min(2, 'Name must be at least 2 characters').max(80),
  categoryId: z.string().min(1).max(40),
  /** Required with the "other" category: what the business does ("Tailor"). */
  customCategory: optionalText(40),
  phone: z.string().trim().min(1, 'Phone number is required').max(32),
  location: z.string().trim().min(2).max(120),
  fullAddress: optionalText(200),
  /** The business's spot from the owner's phone GPS; null clears it. */
  coords: z
    .object({ lat: z.number().min(-90).max(90), lng: z.number().min(-180).max(180) })
    .nullable()
    .optional(),
  description: optionalText(1000),
  openTime: z.number().int().min(0).max(23),
  closeTime: z.number().int().min(1).max(24),
};

/** What the app's onboarding sends to `POST /providers/me`. */
export const createBusinessBody = z
  .object({
    ...businessFields,
    openTime: businessFields.openTime.default(8),
    closeTime: businessFields.closeTime.default(20),
    services: z.array(serviceInput).max(50).default([]),
    workingHours: workingHoursInput.optional(),
    daysOff: z.array(dayOffInput).max(366).default([]),
  })
  .superRefine((b, ctx) => {
    if (b.openTime >= b.closeTime) {
      ctx.addIssue({ code: 'custom', path: ['closeTime'], message: 'Must be after opening time' });
    }
  });
export type CreateBusinessBody = z.infer<typeof createBusinessBody>;

/**
 * What a customer pays upfront (decision 24): a percentage of the price (at least 10), a fixed
 * amount, or the full price. BOTA's floor (10%, at least ETB 50) applies on top.
 */
export const depositSetting = z.discriminatedUnion('type', [
  z.object({ type: z.literal('PERCENT'), percent: z.number().int().min(10).max(100) }),
  z.object({ type: z.literal('FIXED'), amountETB: z.number().int().min(1).max(100_000) }),
  z.object({ type: z.literal('FULL') }),
]);
export type DepositSetting = z.infer<typeof depositSetting>;

/** `PATCH /providers/me`: any subset. Opening hours are set only through the weekly hours. */
export const updateBusinessBody = z.object({
  businessName: businessFields.businessName.optional(),
  categoryId: businessFields.categoryId.optional(),
  customCategory: businessFields.customCategory,
  phone: businessFields.phone.optional(),
  location: businessFields.location.optional(),
  fullAddress: businessFields.fullAddress,
  coords: businessFields.coords,
  description: businessFields.description,
  cancellationPolicy: optionalText(500),
  instantBooking: z.boolean().optional(),
  acceptingBookings: z.boolean().optional(),
  /** How many customers the business serves at the same time (chairs, bays, staff). */
  capacity: z.number().int().min(1).max(50).optional(),
  deposit: depositSetting.optional(),
  /** A customer who cancels later than this many hours before the start keeps no deposit. */
  cancelWindowHours: z.number().int().min(0).max(168).optional(),
  /** Loyalty card: every N completed visits earns the reward; null turns it off. */
  loyalty: z
    .object({
      every: z.number().int().min(2).max(20),
      reward: z.string().trim().min(3).max(80),
    })
    .nullable()
    .optional(),
  /** Remind customers who haven't come back after this many weeks; null turns it off. */
  comeBackWeeks: z.number().int().min(2).max(26).nullable().optional(),
  /** Travel fee added to a home visit, in birr. */
  homeFeeETB: z.number().int().min(0).max(10_000).optional(),
});
export type UpdateBusinessBody = z.infer<typeof updateBusinessBody>;

/** What `ProviderBusinessModel.fromApi` in the app reads. */
export const myBusinessResponse = z.object({
  id: z.string(),
  businessName: z.string(),
  categoryId: z.string(),
  /** The business's own words with the "other" category, else the category's name. */
  categoryName: z.string(),
  categoryNameAm: z.string(),
  customCategory: z.string().nullable(),
  location: z.string(),
  fullAddress: z.string().nullable(),
  coords: z.object({ lat: z.number(), lng: z.number() }).nullable(),
  status: z.enum(['PENDING', 'APPROVED', 'REJECTED', 'SUSPENDED']),
  ratingAvg: z.number(),
  ratingCount: z.number(),
  /** Earliest opening and latest closing of the week, whole hours. Null when closed all week. */
  openTime: z.number().nullable(),
  closeTime: z.number().nullable(),
  logoUrl: z.string().nullable(),
  coverUrl: z.string().nullable(),
  gallery: z.array(z.string()),
  acceptingBookings: z.boolean(),
  capacity: z.number(),
  instantBooking: z.boolean(),
  phone: z.string().nullable(),
  description: z.string().nullable(),
  cancellationPolicy: z.string().nullable(),
  slug: z.string(),
  /** The link to share and print as a QR code; null until the server has a public address. */
  shareUrl: z.string().nullable(),
  deposit: depositSetting,
  cancelWindowHours: z.number(),
  loyalty: z.object({ every: z.number(), reward: z.string() }).nullable(),
  comeBackWeeks: z.number().nullable(),
  homeFeeETB: z.number(),
});
export type MyBusinessResponse = z.infer<typeof myBusinessResponse>;

// ── Services ─────────────────────────────────────────────────────────────────

export const updateServiceBody = serviceInput.partial();
export type UpdateServiceBody = z.infer<typeof updateServiceBody>;

/** What `ProviderServiceModel.fromApi` in the app reads. */
export const myServiceResponse = z.object({
  id: z.string(),
  name: z.string(),
  description: z.string().nullable(),
  durationMins: z.number(),
  priceETB: z.number(),
  isActive: z.boolean(),
  isPremium: z.boolean(),
  atHome: z.boolean(),
  included: z.array(z.string()),
});
export type MyServiceResponse = z.infer<typeof myServiceResponse>;

export const serviceIdParams = z.object({ id: z.string() });

// ── Hours ────────────────────────────────────────────────────────────────────

export const availabilityBody = z.object({
  workingHours: workingHoursInput,
  daysOff: z.array(dayOffInput).max(366),
});
export type AvailabilityBody = z.infer<typeof availabilityBody>;

/** What provider_business_sheets.dart reads back. */
export const availabilityResponse = z.object({
  workingHours: z.array(
    z.object({
      dayOfWeek: z.number(),
      openTime: z.string(),
      closeTime: z.string(),
      breakStart: z.string().nullable(),
      breakEnd: z.string().nullable(),
    }),
  ),
  daysOff: z.array(z.object({ date: z.string(), reason: z.string().nullable() })),
});
export type AvailabilityResponse = z.infer<typeof availabilityResponse>;

// ── Public listing ───────────────────────────────────────────────────────────

export const listProvidersQuery = z.object({
  q: z.string().trim().max(100).optional(),
  category: z.string().max(40).optional(),
  location: z.string().trim().max(120).optional(),
  /** The customer's spot as "lat,lng": adds distanceKm, and sort=near orders by it. */
  near: z
    .string()
    .regex(/^-?\d{1,2}(\.\d+)?,-?\d{1,3}(\.\d+)?$/, 'Use lat,lng')
    .transform((v) => {
      const [lat, lng] = v.split(',').map(Number);
      return { lat: lat ?? 0, lng: lng ?? 0 };
    })
    .refine((p) => Math.abs(p.lat) <= 90 && Math.abs(p.lng) <= 180, 'Out of range')
    .optional(),
  sort: z.enum(['recent', 'rating', 'price', 'popular', 'near']).default('recent'),
  /** Only businesses that come to you (a service offered as a home visit). */
  atHome: z
    .enum(['true', 'false'])
    .transform((v) => v === 'true')
    .optional(),
  limit: z.coerce.number().int().min(1).max(50).default(20),
  offset: z.coerce.number().int().min(0).default(0),
});
export type ListProvidersQuery = z.infer<typeof listProvidersQuery>;

const providerListItem = z.object({
  id: z.string(),
  name: z.string(),
  logoUrl: z.string().nullable(),
  coverUrl: z.string().nullable(),
  isVerified: z.boolean(),
  rating: z.number(),
  reviewCount: z.number(),
  location: z.string(),
  startingPriceETB: z.number(),
  categoryId: z.string(),
  categoryName: z.string(),
  /** Today's hours (Addis Ababa), whole hours. Null when closed today. */
  openTime: z.number().nullable(),
  closeTime: z.number().nullable(),
  /** First bookable start in the next 7 days for the shortest service, or null when full. */
  nextFreeAt: z.string().nullable(),
  /** Straight-line km from `near`, one decimal; null without `near` or a business spot. */
  distanceKm: z.number().nullable(),
  /** Where the business pinned itself, for Directions; null until pinned. */
  coords: z.object({ lat: z.number(), lng: z.number() }).nullable(),
  slug: z.string(),
});
export type ProviderListItem = z.infer<typeof providerListItem>;

export const providerListResponse = z.object({
  providers: z.array(providerListItem),
  total: z.number(),
});

export const providerDetailResponse = providerListItem.extend({
  description: z.string().nullable(),
  phone: z.string().nullable(),
  fullAddress: z.string().nullable(),
  cancellationPolicy: z.string().nullable(),
  gallery: z.array(z.string()),
  /** Hours before the start after which a cancel keeps the deposit. */
  cancelWindowHours: z.number(),
  /** Travel fee for a home visit, in birr (services marked atHome). */
  homeFeeETB: z.number(),
  /** Gifts can be bought for it (it has a payout account for the split). */
  takesGifts: z.boolean(),
  /** The business's loyalty card, when it has one. */
  loyalty: z.object({ every: z.number(), reward: z.string() }).nullable(),
  /** Deals running now. */
  offers: z.array(
    z.object({
      id: z.string(),
      title: z.string(),
      details: z.string().nullable(),
      endsAt: z.string(),
    }),
  ),
  services: z.array(
    z.object({
      id: z.string(),
      name: z.string(),
      description: z.string().nullable(),
      durationMinutes: z.number(),
      priceETB: z.number(),
      /** Paid when booking; null while payments are off. */
      depositETB: z.number().nullable(),
      isPremium: z.boolean(),
      atHome: z.boolean(),
      included: z.array(z.string()),
    }),
  ),
});
export type ProviderDetail = z.infer<typeof providerDetailResponse>;

export const providerIdParams = z.object({ id: z.string() });
/** A share-link name: what `slugify` makes, nothing else (a bad one is simply not found). */
export const providerSlugParams = z.object({ slug: z.string().max(60) });

// ── Earnings ─────────────────────────────────────────────────────────────────

export const earningsQuery = z.object({
  range: z.enum(['week', 'month']).default('week'),
});
export type EarningsQuery = z.infer<typeof earningsQuery>;

/** What provider_earnings_screen.dart reads: the business's share of deposits paid. */
export const earningsResponse = z.object({
  range: z.enum(['week', 'month']),
  totalETB: z.number(),
  /** One a day for a week (Mon to Sun), four for a month; `from` is the first Addis date. */
  bars: z.array(z.object({ label: z.string(), from: z.string(), amountETB: z.number() })),
  /** The newest deposits in the period, at most 20. */
  recent: z.array(
    z.object({
      bookingId: z.string(),
      reference: z.string(),
      customerName: z.string(),
      serviceName: z.string(),
      status: z.string(),
      startsAt: z.string(),
      paidAt: z.string(),
      shareETB: z.number(),
    }),
  ),
});
export type EarningsResponse = z.infer<typeof earningsResponse>;
