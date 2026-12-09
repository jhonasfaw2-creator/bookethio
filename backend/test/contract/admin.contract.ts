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
