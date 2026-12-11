import { z } from 'zod';

export const pageQuery = {
  q: z.string().trim().max(100).optional(),
  limit: z.coerce.number().int().min(1).max(200).default(100),
  offset: z.coerce.number().int().min(0).default(0),
};

export const idParams = z.object({ id: z.string() });

// ── Users ──
export const usersQuery = z.object({
  ...pageQuery,
  role: z.enum(['CUSTOMER', 'PROVIDER', 'ADMIN']).optional(),
});
export type UsersQuery = z.infer<typeof usersQuery>;

export const adminUserResponse = z.object({
  id: z.string(),
  name: z.string(),
  phone: z.string(),
  email: z.string(),
  role: z.enum(['CUSTOMER', 'PROVIDER', 'ADMIN']),
  createdAt: z.string(),
  isActive: z.boolean(),
});
export type AdminUserResponse = z.infer<typeof adminUserResponse>;
export const adminUsersResponse = z.object({ users: z.array(adminUserResponse) });

export const userStatusBody = z.object({ isActive: z.boolean() });

// ── Businesses ──
const businessStatus = z.enum(['PENDING', 'APPROVED', 'REJECTED', 'SUSPENDED']);

export const businessesQuery = z.object({ ...pageQuery, status: businessStatus.optional() });
export type BusinessesQuery = z.infer<typeof businessesQuery>;

export const adminBusinessResponse = z.object({
  id: z.string(),
  name: z.string(),
  category: z.string(),
  location: z.string(),
  ownerName: z.string(),
  phone: z.string(),
  rating: z.number(),
  bookingCount: z.number(),
  status: businessStatus,
  registeredAt: z.string(),
  description: z.string().nullable(),
  ownerEmail: z.string().nullable(),
  ownerPhone: z.string().nullable(),
  services: z.array(
    z.object({
      id: z.string(),
      name: z.string(),
      durationMins: z.number(),
      priceETB: z.number(),
      isActive: z.boolean(),
    }),
  ),
  workingHours: z.array(
    z.object({
      dayOfWeek: z.number(),
      openTime: z.string(),
      closeTime: z.string(),
      breakStart: z.string().nullable(),
      breakEnd: z.string().nullable(),
    }),
  ),
});
export type AdminBusinessResponse = z.infer<typeof adminBusinessResponse>;
export const adminBusinessesResponse = z.object({ businesses: z.array(adminBusinessResponse) });

export const businessStatusBody = z.object({ status: businessStatus });

// ── Bookings ──
/** The four statuses the app's admin screens know. */
const appBookingStatus = z.enum(['PENDING', 'CONFIRMED', 'COMPLETED', 'CANCELLED']);

export const bookingsQuery = z.object({ ...pageQuery, status: appBookingStatus.optional() });
export type BookingsQuery = z.infer<typeof bookingsQuery>;

export const adminBookingResponse = z.object({
  id: z.string(),
  reference: z.string(),
  customerName: z.string(),
  businessName: z.string(),
  serviceName: z.string(),
  amountETB: z.number(),
  scheduledAt: z.string(),
  status: appBookingStatus,
  customerPhone: z.string().nullable(),
  providerPhone: z.string().nullable(),
  durationMinutes: z.number(),
  notes: z.string().nullable(),
});
export type AdminBookingResponse = z.infer<typeof adminBookingResponse>;
export const adminBookingsResponse = z.object({ bookings: z.array(adminBookingResponse) });

// ── Categories ──
const categoryName = z
  .string()
  .trim()
  .min(1)
  .max(40)
  .refine((n) => /[A-Za-z0-9]/.test(n), {
    error: 'Use an English name; add the Amharic one in nameAm',
  });

export const createCategoryBody = z.object({
  name: categoryName,
  iconName: z.string().trim().min(1).max(40),
  nameAm: z.string().trim().max(40).optional(),
});
export type CreateCategoryBody = z.infer<typeof createCategoryBody>;

export const updateCategoryBody = z.object({
  name: categoryName.optional(),
  iconName: z.string().trim().min(1).max(40).optional(),
  nameAm: z.string().trim().max(40).optional(),
  isActive: z.boolean().optional(),
});
export type UpdateCategoryBody = z.infer<typeof updateCategoryBody>;

export const adminCategoryResponse = z.object({
  id: z.string(),
  name: z.string(),
  iconName: z.string(),
  businessCount: z.number(),
  isActive: z.boolean(),
});
export type AdminCategoryResponse = z.infer<typeof adminCategoryResponse>;
export const adminCategoriesResponse = z.object({ categories: z.array(adminCategoryResponse) });

// ── Overview and reports ──
export const adminStatsResponse = z.object({
  totalUsers: z.number(),
  activeBusinesses: z.number(),
  totalBookings: z.number(),
  pendingVerifications: z.number(),
  totalRevenueETB: z.number(),
  newUsersThisWeek: z.number(),
  newBusinessesThisWeek: z.number(),
});
export type AdminStats = z.infer<typeof adminStatsResponse>;

const activityItem = z.object({
  id: z.string(),
  adminName: z.string(),
  action: z.string(),
  entityType: z.string(),
  entityId: z.string(),
  createdAt: z.string(),
});

export const adminOverviewResponse = z.object({
  stats: adminStatsResponse,
  recentBookings: z.array(adminBookingResponse),
  pendingBusinesses: z.array(adminBusinessResponse),
  recentActivity: z.array(activityItem),
});

export const adminReportsResponse = z.object({
  stats: adminStatsResponse,
  bookingStatuses: z.object({
    pending: z.number(),
    confirmed: z.number(),
    completed: z.number(),
    cancelled: z.number(),
  }),
  recentActivity: z.array(activityItem),
});

// ── Payments (decision 28) ──
const refundView = z.object({
  id: z.string(),
  amountETB: z.number(),
  reason: z.enum([
    'BUSINESS_CANCELLED',
    'CUSTOMER_CANCELLED_EARLY',
    'LATE_PAYMENT',
    'DUPLICATE',
    'NO_SHOW_DISPUTE',
  ]),
  status: z.enum(['PENDING', 'SUCCEEDED', 'FAILED']),
  attempts: z.number(),
  lastError: z.string().nullable(),
  /** Settled by hand outside the app. */
  resolvedNote: z.string().nullable(),
  createdAt: z.string(),
});

export const paymentsQuery = z.object({
  ...pageQuery,
  status: z.enum(['PENDING', 'SUCCEEDED', 'FAILED', 'EXPIRED']).optional(),
});
export type PaymentsQuery = z.infer<typeof paymentsQuery>;

export const adminPaymentResponse = z.object({
  id: z.string(),
  bookingId: z.string(),
  bookingReference: z.string(),
  businessName: z.string(),
  customerName: z.string(),
  gateway: z.enum(['MOCK', 'CHAPA', 'TELEBIRR']),
  merchantReference: z.string(),
  status: z.enum(['PENDING', 'SUCCEEDED', 'FAILED', 'EXPIRED']),
  amountETB: z.number(),
  /** The payment company's fee the customer paid on top. */
  customerFeeETB: z.number(),
  platformFeeETB: z.number(),
  /** Paid straight to the business by the company; the rest BOTA holds. */
  splitETB: z.number(),
  paidAt: z.string().nullable(),
  createdAt: z.string(),
  refund: refundView.nullable(),
});
export type AdminPaymentResponse = z.infer<typeof adminPaymentResponse>;
export const adminPaymentsResponse = z.object({ payments: z.array(adminPaymentResponse) });

export const refundsQuery = z.object({
  status: z.enum(['PENDING', 'SUCCEEDED', 'FAILED']).default('FAILED'),
});
export const adminRefundResponse = refundView.extend({
  bookingId: z.string(),
  bookingReference: z.string(),
  businessName: z.string(),
  customerName: z.string(),
  customerPhone: z.string(),
  gateway: z.enum(['MOCK', 'CHAPA', 'TELEBIRR']),
});
export type AdminRefundResponse = z.infer<typeof adminRefundResponse>;
export const adminRefundsResponse = z.object({ refunds: z.array(adminRefundResponse) });
export const resolveRefundBody = z.object({ note: z.string().trim().min(3).max(500) });

export const disputesQuery = z.object({
  status: z.enum(['OPEN', 'REFUNDED', 'REJECTED']).default('OPEN'),
});
export const adminDisputeResponse = z.object({
  id: z.string(),
  bookingId: z.string(),
  bookingReference: z.string(),
  businessName: z.string(),
  businessPhone: z.string(),
  customerName: z.string(),
  customerPhone: z.string(),
  serviceName: z.string(),
  scheduledAt: z.string(),
  noShowAt: z.string().nullable(),
  depositETB: z.number(),
  reason: z.string(),
  status: z.enum(['OPEN', 'REFUNDED', 'REJECTED']),
  decisionNote: z.string().nullable(),
  createdAt: z.string(),
  decidedAt: z.string().nullable(),
});
export type AdminDisputeResponse = z.infer<typeof adminDisputeResponse>;
export const adminDisputesResponse = z.object({ disputes: z.array(adminDisputeResponse) });
export const decideDisputeBody = z.object({
  /** True: the customer gets the deposit back. False: the business keeps it. */
  refund: z.boolean(),
  note: z.string().trim().min(3).max(500),
});

export const adminOwedResponse = z.object({
  businesses: z.array(
    z.object({
      businessId: z.string(),
      businessName: z.string(),
      /** Deposits the business has earned that BOTA holds (not split by Chapa). */
      earnedETB: z.number(),
      paidOutETB: z.number(),
      /** What BOTA still has to send; negative when a refund came after a payout. */
      owedETB: z.number(),
      /** Held until the visit, or a no-show's dispute day, is over. */
      onHoldETB: z.number(),
      payoutAccount: z
        .object({ bankName: z.string(), accountName: z.string(), accountNumber: z.string() })
        .nullable(),
    }),
  ),
});
export const recordPayoutBody = z.object({
  businessId: z.string(),
  amountETB: z.number().positive().max(1_000_000).multipleOf(0.01),
  reference: z.string().trim().min(3).max(100),
  note: z.string().trim().max(500).optional(),
});
export const payoutRecordResponse = z.object({
  id: z.string(),
  businessId: z.string(),
  amountETB: z.number(),
  reference: z.string(),
  createdAt: z.string(),
});
