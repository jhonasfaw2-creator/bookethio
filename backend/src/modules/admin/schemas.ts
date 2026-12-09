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
