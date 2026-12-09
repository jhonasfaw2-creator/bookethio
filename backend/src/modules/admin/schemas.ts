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
