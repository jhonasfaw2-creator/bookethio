import { z } from 'zod';
import { normalizeEthiopianPhone } from '../../lib/phone.js';

export const MAX_DAYS_AHEAD = 60;

export const slotsQuery = z.object({
  serviceId: z.string(),
  days: z.coerce.number().int().min(1).max(MAX_DAYS_AHEAD).default(14),
  /** People booking together: only times with that many chairs side by side. */
  party: z.coerce.number().int().min(1).max(10).default(1),
});

export const slotsResponse = z.object({
  days: z.array(
    z.object({
      date: z.string(),
      isOpen: z.boolean(),
      slots: z.array(z.object({ id: z.string(), start: z.string(), available: z.boolean() })),
    }),
  ),
});
export type SlotsResponse = z.infer<typeof slotsResponse>;

const trimmed = (max: number) => z.string().trim().min(1).max(max);

export const createBookingBody = z
  .object({
    providerId: z.string(),
    serviceId: z.string(),
    scheduledAt: z.iso.datetime({ offset: true }),
    notes: z.string().trim().max(500).optional(),
    /** Booking for someone else: who will actually come. */
    guestName: trimmed(80).optional(),
    guestPhone: z.string().max(20).optional(),
    /** People coming together (a bride and her party), 1 to 10. */
    partySize: z.number().int().min(1).max(10).optional(),
    /** A home visit: the business comes to this address. */
    atHome: z
      .object({
        address: z.string().trim().min(5).max(200),
        lat: z.number().min(-90).max(90).optional(),
        lng: z.number().min(-180).max(180).optional(),
      })
      .optional(),
  })
  .superRefine((d, ctx) => {
    if (d.guestPhone === undefined) return;
    if (d.guestName === undefined) {
      ctx.addIssue({
        code: 'custom',
        path: ['guestName'],
        message: "Add the name of the person you're booking for",
      });
    }
    if (normalizeEthiopianPhone(d.guestPhone) === null) {
      ctx.addIssue({
        code: 'custom',
        path: ['guestPhone'],
        message: 'Not an Ethiopian mobile number',
      });
    }
  });
export type CreateBookingBody = z.infer<typeof createBookingBody>;

export const customerBookingResponse = z.object({
  id: z.string(),
  reference: z.string(),
  status: z.enum([
    'awaiting_payment',
    'pending',
    'confirmed',
    'completed',
    'cancelled',
    'declined',
    'expired',
  ]),
  scheduledAt: z.string(),
  priceETB: z.number(),
  notes: z.string().nullable(),
  provider: z.object({
    id: z.string(),
    name: z.string(),
    location: z.string(),
    phone: z.string().nullable(),
    address: z.string().nullable(),
    coords: z.object({ lat: z.number(), lng: z.number() }).nullable(),
  }),
  service: z.object({ id: z.string(), name: z.string(), durationMinutes: z.number() }),
  guestName: z.string().nullable(),
  guestPhone: z.string().nullable(),
  /** True for a completed visit from the last 30 days with no review yet. */
  canReview: z.boolean(),
  /** Who cancelled ("you" or the business), and why, once cancelled or declined. */
  cancelledBy: z.enum(['you', 'business']).nullable(),
  cancelReason: z.string().nullable(),
  /** People in the booking. */
  partySize: z.number().int(),
  /** Where the business comes for a home visit; null at its own place. */
  atHome: z.object({ address: z.string() }).nullable(),
  review: z.object({ rating: z.number(), comment: z.string().nullable() }).nullable(),
  /** The deposit (decision 24); null for a booking without one. */
  deposit: z
    .object({
      amountETB: z.number(),
      /** What is left to pay at the business. */
      payAtBusinessETB: z.number(),
      /** AWAITING_PAYMENT: pay by then or the time is released. */
      payBy: z.string().nullable(),
      paid: z.boolean(),
      /** Cancel before this for the deposit back (less the payment company's fee). */
      freeCancelUntil: z.string(),
      /** A paid booking may be moved once, before `freeCancelUntil`. */
      canMove: z.boolean(),
      refund: z
        .object({ amountETB: z.number(), status: z.enum(['pending', 'done', 'failed']) })
        .nullable(),
      /** A paid booking the business marked a no-show; the customer may dispute it once. */
      noShow: z
        .object({
          disputeBy: z.string(),
          canDispute: z.boolean(),
          dispute: z.enum(['open', 'refunded', 'rejected']).nullable(),
        })
        .nullable(),
    })
    .nullable(),
});
export type CustomerBooking = z.infer<typeof customerBookingResponse>;

export const customerBookingsResponse = z.object({ bookings: z.array(customerBookingResponse) });

export const bookingIdParams = z.object({ id: z.string() });

/** A short reason for cancelling or declining, shown to the other side. */
export const cancelReason = z.string().trim().min(1).max(200);

/** Either cancel (`{ status: 'CANCELLED' }`) or move (`{ scheduledAt }`), never both. */
export const changeMyBookingBody = z
  .object({
    status: z.literal('CANCELLED').optional(),
    scheduledAt: z.iso.datetime({ offset: true }).optional(),
    /** Why, when cancelling; shown to the business. */
    reason: cancelReason.optional(),
  })
  .superRefine((d, ctx) => {
    if ((d.status === undefined) === (d.scheduledAt === undefined)) {
      ctx.addIssue({
        code: 'custom',
        path: ['status'],
        message: 'Send either status CANCELLED or a new scheduledAt',
      });
    }
  });
export type ChangeMyBookingBody = z.infer<typeof changeMyBookingBody>;

const addisDate = z
  .string()
  .regex(/^\d{4}-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])$/, 'Use YYYY-MM-DD');

export const providerBookingsQuery = z.object({
  status: z
    .enum([
      'PENDING',
      'CONFIRMED',
      'IN_PROGRESS',
      'COMPLETED',
      'CANCELLED',
      'NO_SHOW',
      'DECLINED',
      'EXPIRED',
    ])
    .optional(),
  from: addisDate.optional(),
  to: addisDate.optional(),
});
export type ProviderBookingsQuery = z.infer<typeof providerBookingsQuery>;

export const providerAppointmentResponse = z.object({
  id: z.string(),
  reference: z.string(),
  customerName: z.string(),
  customerPhone: z.string(),
  serviceName: z.string(),
  start: z.string(),
  durationMinutes: z.number(),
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
  /** Deposit the customer paid online; 0 when none. */
  depositPaidETB: z.number(),
  /** Who cancelled, and why, for a cancelled or declined booking. */
  cancelledBy: z.enum(['customer', 'business']).nullable(),
  cancelReason: z.string().nullable(),
  /** "walk_in" when the business added it at the counter. */
  source: z.enum(['online', 'walk_in', 'queue']),
  partySize: z.number().int(),
  /** A home visit: where to go. Null at the business's own place. */
  home: z
    .object({ address: z.string(), lat: z.number().nullable(), lng: z.number().nullable() })
    .nullable(),
});
export type ProviderAppointment = z.infer<typeof providerAppointmentResponse>;

export const providerAppointmentsResponse = z.object({
  bookings: z.array(providerAppointmentResponse),
});

export const providerChangeBody = z.object({
  status: z.enum(['CONFIRMED', 'IN_PROGRESS', 'COMPLETED', 'NO_SHOW', 'CANCELLED', 'DECLINED']),
  /** Why, when cancelling or declining; shown to the customer. */
  reason: cancelReason.optional(),
});
export type ProviderChangeBody = z.infer<typeof providerChangeBody>;

function blankToUndefined(max: number) {
  return z
    .string()
    .trim()
    .max(max)
    .optional()
    .transform((v) => (v === '' ? undefined : v));
}

/** A customer who walked in, added by the business (seat blocked for online bookings). */
export const walkInBody = z.object({
  serviceId: z.string().min(1),
  /** When they sit down; now when left out. Today only. */
  startsAt: z.iso.datetime({ offset: true }).optional(),
  name: blankToUndefined(80),
  phone: blankToUndefined(20),
  notes: blankToUndefined(500),
});
export type WalkInBody = z.infer<typeof walkInBody>;

export const disputeBody = z.object({ reason: z.string().trim().min(1).max(500) });
