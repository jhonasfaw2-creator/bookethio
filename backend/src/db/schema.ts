import { sql } from 'drizzle-orm';
import {
  boolean,
  check,
  date,
  doublePrecision,
  index,
  jsonb,
  integer,
  numeric,
  pgEnum,
  pgTable,
  primaryKey,
  smallint,
  text,
  timestamp,
  uniqueIndex,
  uuid,
} from 'drizzle-orm/pg-core';

const createdAt = () => timestamp('created_at', { withTimezone: true }).notNull().defaultNow();
const updatedAt = () => timestamp('updated_at', { withTimezone: true }).notNull().defaultNow();

// ── Users and login ──────────────────────────────────────────────────────────

export const userRole = pgEnum('user_role', ['CUSTOMER', 'PROVIDER', 'ADMIN']);
export type Role = (typeof userRole.enumValues)[number];

export const users = pgTable('users', {
  id: uuid('id')
    .primaryKey()
    .default(sql`gen_random_uuid()`),
  phone: text('phone').notNull().unique(),
  name: text('name'),
  photoUrl: text('photo_url'),
  /** Null until the user finishes their profile. */
  role: userRole('role'),
  isActive: boolean('is_active').notNull().default(true),
  /** Bumped to invalidate every access token the user holds. */
  tokenVersion: integer('token_version').notNull().default(0),
  createdAt: createdAt(),
  updatedAt: timestamp('updated_at', { withTimezone: true }).notNull().defaultNow(),
});
export type User = typeof users.$inferSelect;

export const otpCodes = pgTable(
  'otp_codes',
  {
    id: uuid('id')
      .primaryKey()
      .default(sql`gen_random_uuid()`),
    phone: text('phone').notNull(),
    /** HMAC of the code; the code itself is never stored. */
    codeHash: text('code_hash').notNull(),
    expiresAt: timestamp('expires_at', { withTimezone: true }).notNull(),
    attempts: integer('attempts').notNull().default(0),
    consumedAt: timestamp('consumed_at', { withTimezone: true }),
    createdAt: createdAt(),
  },
  (t) => [index('otp_codes_phone_created_idx').on(t.phone, t.createdAt)],
);

export const refreshTokens = pgTable(
  'refresh_tokens',
  {
    id: uuid('id')
      .primaryKey()
      .default(sql`gen_random_uuid()`),
    userId: uuid('user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    /** SHA-256 of the token; the token itself is never stored. */
    tokenHash: text('token_hash').notNull().unique(),
    /** All tokens rotated from one login share a family; reuse revokes the family. */
    familyId: uuid('family_id').notNull(),
    expiresAt: timestamp('expires_at', { withTimezone: true }).notNull(),
    revokedAt: timestamp('revoked_at', { withTimezone: true }),
    replacedBy: uuid('replaced_by'),
    createdAt: createdAt(),
  },
  (t) => [
    index('refresh_tokens_user_idx').on(t.userId),
    index('refresh_tokens_family_idx').on(t.familyId),
  ],
);

// ── Categories and providers ─────────────────────────────────────────────────

export const categories = pgTable('categories', {
  /** A readable slug, e.g. `barber`; the app uses it as the category id. */
  id: text('id').primaryKey(),
  name: text('name').notNull(),
  nameAm: text('name_am').notNull(),
  iconName: text('icon_name').notNull(),
  isActive: boolean('is_active').notNull().default(true),
  sortOrder: integer('sort_order').notNull().default(0),
});
export type Category = typeof categories.$inferSelect;

export const businessStatus = pgEnum('business_status', [
  'PENDING',
  'APPROVED',
  'REJECTED',
  'SUSPENDED',
]);
export type BusinessStatus = (typeof businessStatus.enumValues)[number];

export const depositType = pgEnum('deposit_type', ['PERCENT', 'FIXED', 'FULL']);
export type DepositType = (typeof depositType.enumValues)[number];

export const businesses = pgTable(
  'businesses',
  {
    id: uuid('id')
      .primaryKey()
      .default(sql`gen_random_uuid()`),
    ownerId: uuid('owner_id')
      .notNull()
      .unique()
      .references(() => users.id, { onDelete: 'cascade' }),
    /** Share-link name, fixed at creation so printed QR codes keep working. */
    slug: text('slug').notNull().unique(),
    name: text('name').notNull(),
    categoryId: text('category_id')
      .notNull()
      .references(() => categories.id),
    /** With the "other" category: what the business does, in its own words ("Tailor"). */
    customCategory: text('custom_category'),
    phone: text('phone').notNull(),
    location: text('location').notNull(),
    fullAddress: text('full_address'),
    /** Where the business is, from the owner's phone GPS; both null until set. */
    latitude: doublePrecision('latitude'),
    longitude: doublePrecision('longitude'),
    description: text('description'),
    /** The business's own rules on cancelling and lateness, shown on its profile. */
    cancellationPolicy: text('cancellation_policy'),
    logoUrl: text('logo_url'),
    coverUrl: text('cover_url'),
    gallery: text('gallery')
      .array()
      .notNull()
      .default(sql`'{}'::text[]`),
    /** New businesses are listed and bookable right away; APPROVED adds the verified badge. */
    status: businessStatus('status').notNull().default('PENDING'),
    instantBooking: boolean('instant_booking').notNull().default(false),
    acceptingBookings: boolean('accepting_bookings').notNull().default(true),
    /** A live line customers can join from the app (walk-in style businesses). */
    queueOpen: boolean('queue_open').notNull().default(false),
    /** Loyalty card: every this many completed visits earns [loyaltyReward]. Null: off. */
    loyaltyEvery: smallint('loyalty_every'),
    loyaltyReward: text('loyalty_reward'),
    /** Remind customers who haven't come back after this many weeks. Null: off. */
    comeBackWeeks: smallint('come_back_weeks'),
    /** Travel fee added to a home visit, in santim. */
    homeFeeSantim: integer('home_fee_santim').notNull().default(0),
    /** How many customers the business serves at the same time (chairs, bays, staff). */
    capacity: smallint('capacity').notNull().default(1),
    /** What a customer pays upfront to book (decision 24). */
    depositType: depositType('deposit_type').notNull().default('PERCENT'),
    /** PERCENT: whole percent of the price. FIXED: santim. FULL: unused. */
    depositValue: integer('deposit_value').notNull().default(10),
    /** A cancel later than this many hours before the start keeps the deposit. */
    cancelWindowHours: smallint('cancel_window_hours').notNull().default(24),
    /** Where Chapa pays the business's share of deposits (decision 27). All null: not set up. */
    payoutBankSlug: text('payout_bank_slug'),
    payoutBankName: text('payout_bank_name'),
    payoutAccountNumber: text('payout_account_number'),
    payoutAccountName: text('payout_account_name'),
    /** Chapa's id for that account (its "subaccount"), used in every split payment. */
    chapaSubaccountRef: text('chapa_subaccount_ref'),
    ratingAvg: numeric('rating_avg', { precision: 2, scale: 1, mode: 'number' })
      .notNull()
      .default(0),
    ratingCount: integer('rating_count').notNull().default(0),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (t) => [
    index('businesses_category_idx').on(t.categoryId),
    check('businesses_capacity_check', sql`${t.capacity} between 1 and 50`),
    check(
      'businesses_deposit_check',
      sql`(${t.depositType} <> 'PERCENT' or ${t.depositValue} between 10 and 100) and ${t.depositValue} >= 0`,
    ),
    check('businesses_cancel_window_check', sql`${t.cancelWindowHours} between 0 and 168`),
    check(
      'businesses_coords_check',
      sql`(${t.latitude} is null) = (${t.longitude} is null) and (${t.latitude} is null or (${t.latitude} between -90 and 90 and ${t.longitude} between -180 and 180))`,
    ),
    check(
      'businesses_custom_category_check',
      sql`${t.customCategory} is null or char_length(${t.customCategory}) between 2 and 40`,
    ),
  ],
);
export type Business = typeof businesses.$inferSelect;

export const services = pgTable(
  'services',
  {
    id: uuid('id')
      .primaryKey()
      .default(sql`gen_random_uuid()`),
    businessId: uuid('business_id')
      .notNull()
      .references(() => businesses.id, { onDelete: 'cascade' }),
    name: text('name').notNull(),
    description: text('description'),
    durationMins: smallint('duration_mins').notNull(),
    /** Whole santim (1 ETB = 100 santim), so money never rounds. */
    priceSantim: integer('price_santim').notNull(),
    isActive: boolean('is_active').notNull().default(true),
    /** A premium service: shown on its own dark card with what it includes. */
    isPremium: boolean('is_premium').notNull().default(false),
    /** Also done at the customer's place (home visit). */
    atHome: boolean('at_home').notNull().default(false),
    /** What a premium service includes ("Hot towel", "Head massage"). */
    included: text('included')
      .array()
      .notNull()
      .default(sql`'{}'::text[]`),
    /** Soft delete: old bookings still show the service's name. */
    deletedAt: timestamp('deleted_at', { withTimezone: true }),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (t) => [
    index('services_business_idx').on(t.businessId),
    check(
      'services_values_check',
      sql`${t.durationMins} between 5 and 480 and ${t.priceSantim} >= 0`,
    ),
  ],
);
export type Service = typeof services.$inferSelect;

export const workingHours = pgTable(
  'working_hours',
  {
    businessId: uuid('business_id')
      .notNull()
      .references(() => businesses.id, { onDelete: 'cascade' }),
    /** 0 = Sunday … 6 = Saturday. */
    dayOfWeek: smallint('day_of_week').notNull(),
    /** Minutes since midnight, Addis Ababa time. */
    openMin: smallint('open_min').notNull(),
    closeMin: smallint('close_min').notNull(),
    breakStartMin: smallint('break_start_min'),
    breakEndMin: smallint('break_end_min'),
  },
  (t) => [
    primaryKey({ columns: [t.businessId, t.dayOfWeek] }),
    check(
      'working_hours_check',
      sql`${t.dayOfWeek} between 0 and 6
        and ${t.openMin} >= 0 and ${t.closeMin} <= 1440 and ${t.openMin} < ${t.closeMin}
        and ((${t.breakStartMin} is null and ${t.breakEndMin} is null)
          or (${t.breakStartMin} is not null and ${t.breakEndMin} is not null
              and ${t.breakStartMin} >= ${t.openMin} and ${t.breakStartMin} < ${t.breakEndMin}
              and ${t.breakEndMin} <= ${t.closeMin}))`,
    ),
  ],
);
export type WorkingHour = typeof workingHours.$inferSelect;

export const daysOff = pgTable(
  'days_off',
  {
    businessId: uuid('business_id')
      .notNull()
      .references(() => businesses.id, { onDelete: 'cascade' }),
    date: date('date').notNull(),
    reason: text('reason'),
  },
  (t) => [primaryKey({ columns: [t.businessId, t.date] })],
);
export type DayOff = typeof daysOff.$inferSelect;

// ── Bookings ─────────────────────────────────────────────────────────────────

export const bookingStatus = pgEnum('booking_status', [
  /** A paid time, held while the customer pays the deposit (see `paymentDueBy`). */
  'AWAITING_PAYMENT',
  'PENDING',
  'CONFIRMED',
  'IN_PROGRESS',
  'COMPLETED',
  'CANCELLED',
  'NO_SHOW',
  /** The provider said no to a request. */
  'DECLINED',
  /** Nobody answered the request by its respond-by time. */
  'EXPIRED',
]);
export type BookingStatus = (typeof bookingStatus.enumValues)[number];

/** Statuses that hold a time slot. The no-overlap constraint uses the same list. */
export const ACTIVE_STATUSES = ['AWAITING_PAYMENT', 'PENDING', 'CONFIRMED', 'IN_PROGRESS'] as const;

export const cancelledBy = pgEnum('cancelled_by', ['CUSTOMER', 'PROVIDER']);
/** Booked in the app, or added by the business for someone who walked in. */
export const bookingSource = pgEnum('booking_source', ['ONLINE', 'WALK_IN', 'QUEUE']);
/** Someone in a business's live line. */
export const queueStatus = pgEnum('queue_status', [
  'WAITING',
  'CALLED',
  'SEATED',
  'LEFT',
  'SKIPPED',
]);

export const bookings = pgTable(
  'bookings',
  {
    id: uuid('id')
      .primaryKey()
      .default(sql`gen_random_uuid()`),
    /** Short code people can read out loud, e.g. BE-7KQ2MX. */
    reference: text('reference').notNull().unique(),
    customerId: uuid('customer_id')
      .notNull()
      .references(() => users.id),
    businessId: uuid('business_id')
      .notNull()
      .references(() => businesses.id, { onDelete: 'cascade' }),
    serviceId: uuid('service_id')
      .notNull()
      .references(() => services.id),
    startsAt: timestamp('starts_at', { withTimezone: true }).notNull(),
    endsAt: timestamp('ends_at', { withTimezone: true }).notNull(),
    /** The chair this booking holds, 1 … the business's capacity. */
    seat: smallint('seat').notNull().default(1),
    /** People coming together (a bride and her party). Holds seats seat … seat + partySize - 1. */
    partySize: smallint('party_size').notNull().default(1),
    /** A home visit: where the business goes. Null at the business's own place. */
    homeAddress: text('home_address'),
    homeLat: doublePrecision('home_lat'),
    homeLng: doublePrecision('home_lng'),
    source: bookingSource('source').notNull().default('ONLINE'),
    status: bookingStatus('status').notNull(),
    /** Copied from the service at booking time, so later edits don't rewrite history. */
    priceSantim: integer('price_santim').notNull(),
    durationMins: smallint('duration_mins').notNull(),
    notes: text('notes'),
    /** Set when the customer booked for someone else. */
    guestName: text('guest_name'),
    guestPhone: text('guest_phone'),
    cancelledBy: cancelledBy('cancelled_by'),
    /** Why it was cancelled or declined, as the person who did it said. */
    cancelReason: text('cancel_reason'),
    /** A request (PENDING) must be answered by this time, or it expires. Null otherwise. */
    respondBy: timestamp('respond_by', { withTimezone: true }),
    /**
     * When the 24-hour and 2-hour reminders are due. Set when the booking is made or moved, null
     * when that moment had already passed; the reminder job empties each as it claims it.
     */
    remind24hAt: timestamp('remind_24h_at', { withTimezone: true }),
    remind2hAt: timestamp('remind_2h_at', { withTimezone: true }),
    /** The deposit for this booking, fixed when it is made. 0 for a booking without one. */
    depositSantim: integer('deposit_santim').notNull().default(0),
    /** AWAITING_PAYMENT only: the time is released if the deposit isn't paid by then. */
    paymentDueBy: timestamp('payment_due_by', { withTimezone: true }),
    /** Hours before the start after which a cancel keeps the deposit; copied from the business. */
    cancelWindowHours: smallint('cancel_window_hours').notNull().default(24),
    /** How many times the customer moved it; a paid booking may be moved once. */
    moveCount: smallint('move_count').notNull().default(0),
    /** When the business marked it a no-show; a customer who paid may dispute for 24 hours. */
    noShowAt: timestamp('no_show_at', { withTimezone: true }),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (t) => [
    index('bookings_business_starts_idx').on(t.businessId, t.startsAt),
    index('bookings_customer_starts_idx').on(t.customerId, t.startsAt),
    index('bookings_pending_respond_by_idx')
      .on(t.respondBy)
      .where(sql`${t.status} = 'PENDING'`),
    index('bookings_remind_24h_idx')
      .on(t.remind24hAt)
      .where(sql`${t.remind24hAt} is not null`),
    index('bookings_payment_due_idx')
      .on(t.paymentDueBy)
      .where(sql`${t.status} = 'AWAITING_PAYMENT'`),
    index('bookings_remind_2h_idx')
      .on(t.remind2hAt)
      .where(sql`${t.remind2hAt} is not null`),
    check('bookings_time_check', sql`${t.endsAt} > ${t.startsAt}`),
    check('bookings_seat_check', sql`${t.seat} >= 1`),
    check('bookings_deposit_check', sql`${t.depositSantim} between 0 and ${t.priceSantim}`),
  ],
);
export type Booking = typeof bookings.$inferSelect;

// ── Notifications ────────────────────────────────────────────────────────────

export const notifications = pgTable(
  'notifications',
  {
    id: uuid('id')
      .primaryKey()
      .default(sql`gen_random_uuid()`),
    userId: uuid('user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    type: text('type').notNull(),
    title: text('title').notNull(),
    body: text('body').notNull(),
    bookingId: uuid('booking_id').references(() => bookings.id, { onDelete: 'set null' }),
    readAt: timestamp('read_at', { withTimezone: true }),
    /** When the push job handled it (pushed, or skipped: no phone, too old). Null = waiting. */
    pushedAt: timestamp('pushed_at', { withTimezone: true }),
    createdAt: createdAt(),
  },
  (t) => [
    index('notifications_user_created_idx').on(t.userId, t.createdAt.desc()),
    index('notifications_push_waiting_idx')
      .on(t.createdAt)
      .where(sql`${t.pushedAt} is null`),
  ],
);
export type Notification = typeof notifications.$inferSelect;

// ── Reviews ──────────────────────────────────────────────────────────────────

/**
 * One review per completed booking, written by that booking's customer (Fresha's rule: only
 * clients with a completed appointment can review). The business may reply once.
 */
export const reviews = pgTable(
  'reviews',
  {
    id: uuid('id')
      .primaryKey()
      .default(sql`gen_random_uuid()`),
    bookingId: uuid('booking_id')
      .notNull()
      .unique()
      .references(() => bookings.id, { onDelete: 'cascade' }),
    businessId: uuid('business_id')
      .notNull()
      .references(() => businesses.id, { onDelete: 'cascade' }),
    customerId: uuid('customer_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    rating: smallint('rating').notNull(),
    comment: text('comment'),
    reply: text('reply'),
    repliedAt: timestamp('replied_at', { withTimezone: true }),
    /** Hidden from everyone after reports (3 or more) or by an admin; out of the rating. */
    hiddenAt: timestamp('hidden_at', { withTimezone: true }),
    createdAt: createdAt(),
  },
  (t) => [
    check('reviews_rating_range', sql`${t.rating} between 1 and 5`),
    index('reviews_business_created_idx').on(t.businessId, t.createdAt.desc()),
  ],
);

/**
 * Someone saying a review is offensive, spam or shares personal details (App Store Review
 * Guideline 1.2: a way to report user content, and a timely response). One per person.
 */
/** One person in a business's live line, in the order they joined. */
export const queueEntries = pgTable(
  'queue_entries',
  {
    id: uuid('id')
      .primaryKey()
      .default(sql`gen_random_uuid()`),
    businessId: uuid('business_id')
      .notNull()
      .references(() => businesses.id, { onDelete: 'cascade' }),
    customerId: uuid('customer_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    serviceId: uuid('service_id')
      .notNull()
      .references(() => services.id, { onDelete: 'cascade' }),
    status: queueStatus('status').notNull().default('WAITING'),
    joinedAt: timestamp('joined_at', { withTimezone: true }).notNull(),
    calledAt: timestamp('called_at', { withTimezone: true }),
    endedAt: timestamp('ended_at', { withTimezone: true }),
    /** The booking made when they were seated. */
    bookingId: uuid('booking_id').references(() => bookings.id, { onDelete: 'set null' }),
  },
  (t) => [
    index('queue_entries_business_idx').on(t.businessId, t.joinedAt),
    // One place in a line at a time per person per business.
    uniqueIndex('queue_entries_one_active')
      .on(t.businessId, t.customerId)
      .where(sql`${t.status} in ('WAITING', 'CALLED')`),
  ],
);
export type QueueEntry = typeof queueEntries.$inferSelect;

/** A loyalty reward handed over, at that many completed visits. */
export const loyaltyRedemptions = pgTable(
  'loyalty_redemptions',
  {
    id: uuid('id')
      .primaryKey()
      .default(sql`gen_random_uuid()`),
    businessId: uuid('business_id')
      .notNull()
      .references(() => businesses.id, { onDelete: 'cascade' }),
    phone: text('phone').notNull(),
    atVisits: integer('at_visits').notNull(),
    createdAt: createdAt(),
  },
  (t) => [index('loyalty_redemptions_lookup').on(t.businessId, t.phone)],
);

/** A deal a business shows on its page and on Home until it ends. */
export const offers = pgTable(
  'offers',
  {
    id: uuid('id')
      .primaryKey()
      .default(sql`gen_random_uuid()`),
    businessId: uuid('business_id')
      .notNull()
      .references(() => businesses.id, { onDelete: 'cascade' }),
    title: text('title').notNull(),
    details: text('details'),
    endsAt: timestamp('ends_at', { withTimezone: true }).notNull(),
    createdAt: createdAt(),
  },
  (t) => [index('offers_business_ends_idx').on(t.businessId, t.endsAt)],
);
export type Offer = typeof offers.$inferSelect;

/** A "come back" reminder sent after this completed visit (never twice for one visit). */
export const comeBackSent = pgTable('come_back_sent', {
  bookingId: uuid('booking_id')
    .primaryKey()
    .references(() => bookings.id, { onDelete: 'cascade' }),
  sentAt: timestamp('sent_at', { withTimezone: true }).notNull(),
});

/** A business's private note about one of its customers, keyed by phone number. */
export const customerNotes = pgTable(
  'customer_notes',
  {
    businessId: uuid('business_id')
      .notNull()
      .references(() => businesses.id, { onDelete: 'cascade' }),
    phone: text('phone').notNull(),
    note: text('note').notNull(),
    updatedAt: updatedAt(),
  },
  (t) => [primaryKey({ columns: [t.businessId, t.phone] })],
);

export const reviewReports = pgTable(
  'review_reports',
  {
    id: uuid('id')
      .primaryKey()
      .default(sql`gen_random_uuid()`),
    reviewId: uuid('review_id')
      .notNull()
      .references(() => reviews.id, { onDelete: 'cascade' }),
    reporterId: uuid('reporter_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    reason: text('reason').notNull(),
    createdAt: createdAt(),
  },
  (t) => [uniqueIndex('review_reports_once').on(t.reviewId, t.reporterId)],
);
export type ReviewReport = typeof reviewReports.$inferSelect;
export type Review = typeof reviews.$inferSelect;

export const devicePlatform = pgEnum('device_platform', ['android', 'ios', 'web']);

/** A phone's push token (Firebase Cloud Messaging). One per phone; a person may have several. */
export const deviceTokens = pgTable(
  'device_tokens',
  {
    id: uuid('id')
      .primaryKey()
      .default(sql`gen_random_uuid()`),
    userId: uuid('user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    token: text('token').notNull().unique(),
    platform: devicePlatform('platform').notNull(),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (t) => [index('device_tokens_user_idx').on(t.userId)],
);
export type DeviceToken = typeof deviceTokens.$inferSelect;

export const notificationPrefs = pgTable('notification_prefs', {
  userId: uuid('user_id')
    .primaryKey()
    .references(() => users.id, { onDelete: 'cascade' }),
  inAppEnabled: boolean('in_app_enabled').notNull().default(true),
});

// ── Idempotency keys ─────────────────────────────────────────────────────────

/**
 * Remembers the answer to a request the app may send more than once (weak network, double tap),
 * so the retry gets the same answer instead of doing the work twice. Stripe's design; see
 * docs/ENGINEERING-PRINCIPLES.md decision 3.
 */
export const idempotencyKeys = pgTable(
  'idempotency_keys',
  {
    id: uuid('id')
      .primaryKey()
      .default(sql`gen_random_uuid()`),
    userId: uuid('user_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    key: text('key').notNull(),
    /** sha256 of method, path and body, so a key reused for another request is caught. */
    requestHash: text('request_hash').notNull(),
    responseCode: smallint('response_code'),
    responseBody: jsonb('response_body'),
    createdAt: timestamp('created_at', { withTimezone: true }).notNull(),
  },
  (t) => [
    uniqueIndex('idempotency_keys_user_key_unique').on(t.userId, t.key),
    index('idempotency_keys_created_idx').on(t.createdAt),
  ],
);

// ── Admin audit log ──────────────────────────────────────────────────────────

/**
 * Every admin change, written in the same transaction as the change. Append-only: a trigger
 * (migration 0008) refuses UPDATE and DELETE, so history can't be rewritten (OWASP A09).
 */
export const adminAuditLog = pgTable(
  'admin_audit_log',
  {
    id: uuid('id')
      .primaryKey()
      .default(sql`gen_random_uuid()`),
    adminId: uuid('admin_id')
      .notNull()
      .references(() => users.id),
    action: text('action').notNull(),
    entityType: text('entity_type').notNull(),
    entityId: text('entity_id').notNull(),
    /** Ids and statuses only, never phones or names. */
    details: jsonb('details'),
    createdAt: timestamp('created_at', { withTimezone: true }).notNull(),
  },
  (t) => [index('admin_audit_log_created_idx').on(t.createdAt.desc())],
);
export type AdminAuditEntry = typeof adminAuditLog.$inferSelect;

// ── Payments ─────────────────────────────────────────────────────────────────

export const paymentGateway = pgEnum('payment_gateway', ['MOCK', 'CHAPA', 'TELEBIRR']);
export type PaymentGatewayName = (typeof paymentGateway.enumValues)[number];

export const paymentStatus = pgEnum('payment_status', [
  /** Checkout started; not paid yet. */
  'PENDING',
  'SUCCEEDED',
  'FAILED',
  /** Never paid before the hold ended, or replaced by another try. */
  'EXPIRED',
]);
export type PaymentStatus = (typeof paymentStatus.enumValues)[number];

export const giftStatus = pgEnum('gift_status', ['AWAITING_PAYMENT', 'ACTIVE', 'USED', 'EXPIRED']);

/**
 * A gift of money to spend at one business, bought in the app and paid through Chapa (the
 * business's 90% straight to its payout account). The recipient shows the code at the business,
 * which takes the amount off the bill. Lasts a year.
 */
export const gifts = pgTable(
  'gifts',
  {
    id: uuid('id')
      .primaryKey()
      .default(sql`gen_random_uuid()`),
    /** What the recipient shows: 8 letters and digits, no 0/O/1/I. */
    code: text('code').notNull().unique(),
    businessId: uuid('business_id')
      .notNull()
      .references(() => businesses.id, { onDelete: 'cascade' }),
    buyerId: uuid('buyer_id')
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    recipientName: text('recipient_name').notNull(),
    recipientPhone: text('recipient_phone').notNull(),
    message: text('message'),
    amountSantim: integer('amount_santim').notNull(),
    /** What is left to spend. */
    balanceSantim: integer('balance_santim').notNull(),
    status: giftStatus('status').notNull().default('AWAITING_PAYMENT'),
    paidAt: timestamp('paid_at', { withTimezone: true }),
    expiresAt: timestamp('expires_at', { withTimezone: true }),
    createdAt: createdAt(),
  },
  (t) => [
    index('gifts_recipient_idx').on(t.recipientPhone),
    check('gifts_balance_check', sql`${t.balanceSantim} between 0 and ${t.amountSantim}`),
  ],
);
export type Gift = typeof gifts.$inferSelect;

/** One try at paying a booking's deposit, with one payment company (decision 25). */
export const payments = pgTable(
  'payments',
  {
    id: uuid('id')
      .primaryKey()
      .default(sql`gen_random_uuid()`),
    /** What was paid for: a booking's deposit, or a gift. Exactly one of the two. */
    bookingId: uuid('booking_id').references(() => bookings.id, { onDelete: 'cascade' }),
    giftId: uuid('gift_id').references(() => gifts.id, { onDelete: 'cascade' }),
    gateway: paymentGateway('gateway').notNull(),
    /** Our reference sent to the company: letters and digits only, 20 at most (Chapa's limit). */
    merchantReference: text('merchant_reference').notNull().unique(),
    /** The company's own reference, once known. */
    gatewayReference: text('gateway_reference'),
    status: paymentStatus('status').notNull().default('PENDING'),
    amountSantim: integer('amount_santim').notNull(),
    /** BOTA's share of the amount (decision 24); the rest is the business's. */
    platformFeeSantim: integer('platform_fee_santim').notNull(),
    /** Paid by the company straight to the business (Chapa split). 0: BOTA holds it all. */
    splitSantim: integer('split_santim').notNull().default(0),
    /** The company's fee the customer paid on top of the deposit (Chapa's default). */
    customerFeeSantim: integer('customer_fee_santim').notNull().default(0),
    /** What the payment company charged, once known; an early customer cancel doesn't get it back. */
    gatewayFeeSantim: integer('gateway_fee_santim').notNull().default(0),
    checkoutUrl: text('checkout_url'),
    expiresAt: timestamp('expires_at', { withTimezone: true }),
    paidAt: timestamp('paid_at', { withTimezone: true }),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (t) => [
    index('payments_booking_idx').on(t.bookingId),
    index('payments_pending_idx')
      .on(t.createdAt)
      .where(sql`${t.status} = 'PENDING'`),
    check('payments_for_one_thing', sql`(${t.bookingId} is null) <> (${t.giftId} is null)`),
    check(
      'payments_amount_check',
      sql`${t.amountSantim} > 0 and ${t.platformFeeSantim} between 0 and ${t.amountSantim} and ${t.splitSantim} between 0 and ${t.amountSantim} - ${t.platformFeeSantim}`,
    ),
  ],
);
export type Payment = typeof payments.$inferSelect;

export const refundReason = pgEnum('refund_reason', [
  'BUSINESS_CANCELLED',
  'CUSTOMER_CANCELLED_EARLY',
  /** Paid after the hold ended and the time was gone. */
  'LATE_PAYMENT',
  /** A second payment for a booking already paid. */
  'DUPLICATE',
  /** An admin agreed the customer was not a no-show. */
  'NO_SHOW_DISPUTE',
]);
export const refundStatus = pgEnum('refund_status', ['PENDING', 'SUCCEEDED', 'FAILED']);
export type RefundStatus = (typeof refundStatus.enumValues)[number];

/**
 * Money going back to a customer. Written in the same transaction as the cancel and sent to the
 * payment company afterwards by a job, with this row's id as the idempotency key (decision 25).
 */
export const refunds = pgTable(
  'refunds',
  {
    id: uuid('id')
      .primaryKey()
      .default(sql`gen_random_uuid()`),
    paymentId: uuid('payment_id')
      .notNull()
      .references(() => payments.id, { onDelete: 'cascade' }),
    amountSantim: integer('amount_santim').notNull(),
    reason: refundReason('reason').notNull(),
    status: refundStatus('status').notNull().default('PENDING'),
    gatewayReference: text('gateway_reference'),
    /** When the company accepted it. Set while PENDING: sent, waiting for the company to finish. */
    sentAt: timestamp('sent_at', { withTimezone: true }),
    attempts: smallint('attempts').notNull().default(0),
    lastError: text('last_error'),
    /** Settled by hand: the admin who marked it done outside the app, and how it was done. */
    resolvedBy: uuid('resolved_by').references(() => users.id),
    resolvedNote: text('resolved_note'),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (t) => [
    /** One refund per payment: every refund we make returns what is due in one go. */
    uniqueIndex('refunds_payment_unique').on(t.paymentId),
    index('refunds_pending_idx')
      .on(t.createdAt)
      .where(sql`${t.status} = 'PENDING'`),
    check('refunds_amount_check', sql`${t.amountSantim} > 0`),
  ],
);
export type Refund = typeof refunds.$inferSelect;

// ── Disputes and payouts (admin) ─────────────────────────────────────────────

/** OPEN until an admin decides: REFUNDED (the customer gets the deposit back) or REJECTED. */
export const disputeStatus = pgEnum('dispute_status', ['OPEN', 'REFUNDED', 'REJECTED']);
export type DisputeStatus = (typeof disputeStatus.enumValues)[number];

/** A customer says they were not a no-show. One per booking. */
export const noShowDisputes = pgTable(
  'no_show_disputes',
  {
    id: uuid('id')
      .primaryKey()
      .default(sql`gen_random_uuid()`),
    bookingId: uuid('booking_id')
      .notNull()
      .unique()
      .references(() => bookings.id, { onDelete: 'cascade' }),
    reason: text('reason').notNull(),
    status: disputeStatus('status').notNull().default('OPEN'),
    decidedBy: uuid('decided_by').references(() => users.id),
    decidedAt: timestamp('decided_at', { withTimezone: true }),
    /** The admin's reason, shown to both sides. */
    decisionNote: text('decision_note'),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (t) => [
    index('no_show_disputes_open_idx')
      .on(t.createdAt)
      .where(sql`${t.status} = 'OPEN'`),
    check('no_show_disputes_reason_check', sql`char_length(${t.reason}) between 1 and 500`),
  ],
);
export type NoShowDispute = typeof noShowDisputes.$inferSelect;

/**
 * Money BOTA sent a business by hand for deposits it held (no Chapa subaccount yet). What BOTA
 * still owes is the kept deposits less these.
 */
export const businessPayouts = pgTable(
  'business_payouts',
  {
    id: uuid('id')
      .primaryKey()
      .default(sql`gen_random_uuid()`),
    businessId: uuid('business_id')
      .notNull()
      .references(() => businesses.id, { onDelete: 'cascade' }),
    amountSantim: integer('amount_santim').notNull(),
    /** The bank or telebirr transfer reference. */
    reference: text('reference').notNull(),
    note: text('note'),
    adminId: uuid('admin_id')
      .notNull()
      .references(() => users.id),
    createdAt: createdAt(),
  },
  (t) => [
    index('business_payouts_business_idx').on(t.businessId),
    check('business_payouts_amount_check', sql`${t.amountSantim} > 0`),
  ],
);
export type BusinessPayout = typeof businessPayouts.$inferSelect;
