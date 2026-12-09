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
