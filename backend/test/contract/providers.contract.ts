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
  coords: z.object({ lat: z.number(), lng: z.number() }).nullable(),
  status: z.enum(['PENDING', 'APPROVED', 'REJECTED', 'SUSPENDED']),
  ratingAvg: z.number(),
  ratingCount: z.number().int(),
  openTime: z.number().int().nullable(),
  closeTime: z.number().int().nullable(),
  logoUrl: z.string().nullable(),
  coverUrl: z.string().nullable(),
  gallery: z.array(z.string()),
  acceptingBookings: z.boolean(),
  capacity: z.number().int().min(1),
  instantBooking: z.boolean(),
  phone: z.string().nullable(),
  description: z.string().nullable(),
  cancellationPolicy: z.string().nullable(),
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

/** `ServiceProviderModel.fromApi`: one provider in the public list. */
export const providerListItemContract = z.object({
  id: z.string().min(1),
  name: z.string().min(1),
  logoUrl: z.string().nullable(),
  coverUrl: z.string().nullable(),
  isVerified: z.boolean(),
  rating: z.number(),
  reviewCount: z.number().int(),
  location: z.string(),
  startingPriceETB: z.number(),
  categoryId: z.string(),
  categoryName: z.string(),
  openTime: z.number().int().nullable(),
  closeTime: z.number().int().nullable(),
  nextFreeAt: z.iso.datetime().nullable(),
  distanceKm: z.number().nullable(),
  coords: z.object({ lat: z.number(), lng: z.number() }).nullable(),
  slug: z.string().min(1),
});
export const providerListContract = z.object({
  providers: z.array(providerListItemContract),
  total: z.number().int(),
});

/** `ServiceProviderModel.fromDetailApi` plus `ServiceModel.fromApi` (note `durationMinutes`). */
export const providerDetailContract = providerListItemContract.extend({
  description: z.string().nullable(),
  phone: z.string().nullable(),
  fullAddress: z.string().nullable(),
  cancellationPolicy: z.string().nullable(),
  gallery: z.array(z.string()),
  services: z.array(
    z.object({
      id: z.string().min(1),
      name: z.string().min(1),
      description: z.string().nullable(),
      durationMinutes: z.number().int(),
      priceETB: z.number(),
    }),
  ),
});
