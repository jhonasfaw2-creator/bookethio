import { z } from 'zod';

/**
 * Mirror what the app's admin parsers read (app/lib/services/admin_api.dart). Written
 * independently of the server's schemas, so a change that would break the app fails here.
 */

const isoUtc = z.string().regex(/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?Z$/);

/** `AdminApi._user`. */
export const adminUserContract = z.object({
  id: z.string().min(1),
  name: z.string(),
  phone: z.string(),
  email: z.string(),
  role: z.enum(['CUSTOMER', 'PROVIDER', 'ADMIN']),
  createdAt: isoUtc,
  isActive: z.boolean(),
});
export const adminUsersContract = z.object({ users: z.array(adminUserContract) });

/** One `recentActivity` item, as the overview and reports screens print it. */
export const activityContract = z.object({
  id: z.string().min(1),
  adminName: z.string(),
  action: z.string(),
  entityType: z.string(),
  entityId: z.string(),
  createdAt: isoUtc,
});

/** `AdminApi._business`. */
export const adminBusinessContract = z.object({
  id: z.string().min(1),
  name: z.string(),
  category: z.string(),
  location: z.string(),
  ownerName: z.string(),
  phone: z.string(),
  rating: z.number(),
  bookingCount: z.number().int(),
  status: z.enum(['PENDING', 'APPROVED', 'REJECTED', 'SUSPENDED']),
  registeredAt: isoUtc,
  description: z.string().nullable(),
  ownerEmail: z.string().nullable(),
  ownerPhone: z.string().nullable(),
  services: z.array(
    z.object({
      id: z.string(),
      name: z.string(),
      durationMins: z.number().int(),
      priceETB: z.number(),
      isActive: z.boolean(),
    }),
  ),
  workingHours: z.array(
    z.object({
      dayOfWeek: z.number().int(),
      openTime: z.string(),
      closeTime: z.string(),
      breakStart: z.string().nullable(),
      breakEnd: z.string().nullable(),
    }),
  ),
});
export const adminBusinessesContract = z.object({ businesses: z.array(adminBusinessContract) });

/** `AdminApi._booking`. The app knows four statuses only. */
export const adminBookingContract = z.object({
  id: z.string().min(1),
  reference: z.string(),
  customerName: z.string(),
  businessName: z.string(),
  serviceName: z.string(),
  amountETB: z.number(),
  scheduledAt: isoUtc,
  status: z.enum(['PENDING', 'CONFIRMED', 'COMPLETED', 'CANCELLED']),
  customerPhone: z.string().nullable(),
  providerPhone: z.string().nullable(),
  durationMinutes: z.number().int(),
  notes: z.string().nullable(),
});
export const adminBookingsContract = z.object({ bookings: z.array(adminBookingContract) });

/** `AdminApi._category`. */
export const adminCategoryContract = z.object({
  id: z.string().min(1),
  name: z.string(),
  iconName: z.string(),
  businessCount: z.number().int(),
  isActive: z.boolean(),
});
export const adminCategoriesContract = z.object({ categories: z.array(adminCategoryContract) });

/** `AdminApi._stats`. */
export const adminStatsContract = z.object({
  totalUsers: z.number().int(),
  activeBusinesses: z.number().int(),
  totalBookings: z.number().int(),
  pendingVerifications: z.number().int(),
  totalRevenueETB: z.number(),
  newUsersThisWeek: z.number().int(),
  newBusinessesThisWeek: z.number().int(),
});

/** `AdminApi.overview`. */
export const adminOverviewContract = z.object({
  stats: adminStatsContract,
  recentBookings: z.array(adminBookingContract),
  pendingBusinesses: z.array(adminBusinessContract),
  recentActivity: z.array(activityContract),
});

/** `AdminReportsScreen`: stats, `bookingStatuses` and `recentActivity`. */
export const adminReportsContract = z.object({
  stats: adminStatsContract,
  bookingStatuses: z.object({
    pending: z.number().int(),
    confirmed: z.number().int(),
    completed: z.number().int(),
    cancelled: z.number().int(),
  }),
  recentActivity: z.array(activityContract),
});
