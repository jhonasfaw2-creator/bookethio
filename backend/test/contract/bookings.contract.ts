import { z } from 'zod';

/**
 * Mirror what the Flutter app's parsers read (app/lib/models/*.dart) for slots, bookings and
 * notifications. Written independently of the server's schemas, so a breaking change fails here.
 */

const isoUtc = z.string().regex(/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?Z$/);

/** `AppNotification.fromApi`. */
export const notificationContract = z.object({
  id: z.string().min(1),
  type: z.enum([
    'BOOKING_REQUESTED',
    'BOOKING_CONFIRMED',
    'BOOKING_DECLINED',
    'BOOKING_CANCELLED',
    'BOOKING_RESCHEDULED',
    'BOOKING_EXPIRED',
  ]),
  title: z.string().min(1),
  body: z.string().min(1),
  bookingId: z.string().nullable(),
  readAt: isoUtc.nullable(),
  createdAt: isoUtc,
});

/** `NotificationApi.listMine`. */
export const notificationListContract = z.object({
  notifications: z.array(notificationContract),
  unreadCount: z.number().int().min(0),
});

/** `NotificationApi.getInAppEnabled` / `setInAppEnabled`. */
export const notificationPrefsContract = z.object({ inAppNotificationsEnabled: z.boolean() });

/** `ProviderAvailabilityModel.fromApi`. */
export const availabilityContract = z.object({
  days: z.array(
    z.object({
      date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/),
      isOpen: z.boolean(),
      slots: z.array(z.object({ id: z.string().min(1), start: isoUtc, available: z.boolean() })),
    }),
  ),
});
export type AvailabilityContract = z.infer<typeof availabilityContract>;

/** `CustomerBookingModel.fromApi`. `status` is lowercase so the app's buttons behave. */
export const customerBookingContract = z.object({
  id: z.string().min(1),
  reference: z.string(),
  status: z.enum(['pending', 'confirmed', 'completed', 'cancelled', 'declined', 'expired']),
  scheduledAt: isoUtc,
  priceETB: z.number(),
  notes: z.string().nullable(),
  provider: z.object({
    id: z.string().min(1),
    name: z.string(),
    location: z.string().nullable(),
    phone: z.string().nullable(),
    address: z.string().nullable(),
    coords: z.object({ lat: z.number(), lng: z.number() }).nullable(),
  }),
  service: z.object({
    id: z.string().min(1),
    name: z.string(),
    durationMinutes: z.number().int(),
  }),
  guestName: z.string().nullable(),
  guestPhone: z.string().nullable(),
  cancelledBy: z.enum(['you', 'business']).nullable(),
  cancelReason: z.string().nullable(),
  partySize: z.number().int(),
  atHome: z.object({ address: z.string() }).nullable(),
});
export type CustomerBookingContract = z.infer<typeof customerBookingContract>;

export const customerBookingsContract = z.object({ bookings: z.array(customerBookingContract) });

/** `ProviderAppointmentModel.fromApi`. `status` is uppercase. */
export const providerAppointmentContract = z.object({
  id: z.string().min(1),
  reference: z.string(),
  customerName: z.string(),
  customerPhone: z.string(),
  serviceName: z.string(),
  start: isoUtc,
  durationMinutes: z.number().int(),
  priceETB: z.number(),
  status: z.enum([
    'PENDING',
    'CONFIRMED',
    'IN_PROGRESS',
    'COMPLETED',
    'CANCELLED',
    'NO_SHOW',
    'DECLINED',
    'EXPIRED',
  ]),
  notes: z.string().nullable(),
  bookedBy: z.object({ name: z.string(), phone: z.string() }).nullable(),
  cancelledBy: z.enum(['customer', 'business']).nullable(),
  cancelReason: z.string().nullable(),
  source: z.enum(['online', 'walk_in', 'queue']),
  partySize: z.number().int(),
  home: z
    .object({ address: z.string(), lat: z.number().nullable(), lng: z.number().nullable() })
    .nullable(),
});
export type ProviderAppointmentContract = z.infer<typeof providerAppointmentContract>;

export const providerAppointmentsContract = z.object({
  bookings: z.array(providerAppointmentContract),
});
