import { z } from 'zod';

export const NOTIFICATION_TYPES = [
  'BOOKING_REQUESTED',
  'BOOKING_CONFIRMED',
  'BOOKING_DECLINED',
  'BOOKING_CANCELLED',
  'BOOKING_RESCHEDULED',
  'BOOKING_EXPIRED',
  'BOOKING_REMINDER',
  /** A deposit is on its way back to the customer. */
  'PAYMENT_REFUNDED',
  /** The business marked a paid booking a no-show; the customer may dispute it. */
  'BOOKING_NO_SHOW',
  /** To the business: a customer disputes a no-show. */
  'NO_SHOW_DISPUTED',
  /** To both sides: an admin decided a no-show dispute. */
  'DISPUTE_DECIDED',
  /** To the business: BOTA sent the deposits it held. */
  'PAYOUT_SENT',
  /** To a customer in a live line: it's their turn. */
  'QUEUE_CALLED',
  /** To a customer in a live line: the business moved on without them. */
  'QUEUE_SKIPPED',
  /** To a customer who hasn't been back in a while. */
  'COME_BACK',
  /** To a customer whose loyalty card is full. */
  'LOYALTY_REWARD',
  /** To a gift's buyer, once it is paid. */
  'GIFT_SENT',
  /** To a gift's recipient who has a BOTA account. */
  'GIFT_RECEIVED',
] as const;
export type NotificationType = (typeof NOTIFICATION_TYPES)[number];

export const notificationResponse = z.object({
  id: z.string(),
  type: z.enum(NOTIFICATION_TYPES),
  title: z.string(),
  body: z.string(),
  bookingId: z.string().nullable(),
  readAt: z.string().nullable(),
  createdAt: z.string(),
});
export type NotificationResponse = z.infer<typeof notificationResponse>;

export const notificationListQuery = z.object({
  limit: z.coerce.number().int().min(1).max(100).default(50),
  offset: z.coerce.number().int().min(0).default(0),
});

export const notificationListResponse = z.object({
  notifications: z.array(notificationResponse),
  unreadCount: z.number().int(),
});

/** Any id string: a malformed id is simply not found. */
export const notificationIdParams = z.object({ id: z.string() });

export const readAllResponse = z.object({ updated: z.number().int() });

export const prefsBody = z.object({ inAppNotificationsEnabled: z.boolean() });
export const prefsResponse = prefsBody;
