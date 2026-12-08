import { z } from 'zod';

/**
 * Mirror what the Flutter app's parsers read (app/lib/models/*.dart). Written independently of
 * the server's own schemas, so a server change that would break the app fails here.
 */

/** `CategoryModel.fromApi`: `name` is read `as String`. */
export const categoriesContract = z.object({
  categories: z.array(
    z.object({
      id: z.string().min(1),
      name: z.string().min(1),
      nameAm: z.string(),
      iconName: z.string(),
    }),
  ),
});

/** `ProviderBusinessModel.fromApi`: the provider's own business (`/providers/me`). */
export const myBusinessContract = z.object({
  id: z.string().min(1),
  businessName: z.string().min(1),
  categoryId: z.string().min(1),
  categoryName: z.string(),
  categoryNameAm: z.string(),
  location: z.string(),
  fullAddress: z.string().nullable(),
  status: z.enum(['PENDING', 'APPROVED', 'REJECTED', 'SUSPENDED']),
  ratingAvg: z.number(),
  ratingCount: z.number().int(),
  openTime: z.number().int(),
  closeTime: z.number().int(),
  logoUrl: z.string().nullable(),
  coverUrl: z.string().nullable(),
  gallery: z.array(z.string()),
  acceptingBookings: z.boolean(),
  instantBooking: z.boolean(),
  phone: z.string().nullable(),
  description: z.string().nullable(),
  slug: z.string().min(1),
});
export type MyBusinessContract = z.infer<typeof myBusinessContract>;

/** `ProviderServiceModel.fromApi`: the provider's own services (note `durationMins`). */
export const myServiceContract = z.object({
  id: z.string().min(1),
  name: z.string().min(1),
  description: z.string().nullable(),
  durationMins: z.number().int(),
  priceETB: z.number(),
  isActive: z.boolean(),
});
export const myServicesContract = z.object({ services: z.array(myServiceContract) });
