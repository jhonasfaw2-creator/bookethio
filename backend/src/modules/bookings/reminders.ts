import { and, eq, gt, inArray, isNotNull, lte, ne, or } from 'drizzle-orm';
import type { Db } from '../../db/client.js';
import { bookings, businesses, services, users, type Booking } from '../../db/schema.js';
import { formatAddisDateTime } from '../../lib/clock-time.js';
import type { SmsSender } from '../../lib/sms.js';
import { notify } from '../notifications/service.js';

const HOUR_MS = 3_600_000;

/** The two reminders: how long before the start each is sent, and its title. */
const REMINDERS = {
  day: { hours: 24, title: (service: string) => `Tomorrow: ${service}` },
  soon: { hours: 2, title: (service: string) => `In 2 hours: ${service}` },
} as const;

/**
 * When a booking starting at `startsAt`, made or moved at `now`, should be reminded. A reminder
 * whose moment has already passed is not due at all: someone who books for three hours from now
 * gets only the 2-hour reminder, and someone booking for in an hour gets none (Fresha's rule).
 */
export function remindersDue(
  startsAt: Date,
  now: Date,
): { remind24hAt: Date | null; remind2hAt: Date | null } {
  const before = (hours: number) => {
    const at = new Date(startsAt.getTime() - hours * HOUR_MS);
    return at > now ? at : null;
  };
  return { remind24hAt: before(REMINDERS.day.hours), remind2hAt: before(REMINDERS.soon.hours) };
}

/** A due time, or null when it is already past. Used when a request is accepted late. */
export function dropPast(due: Date | null, now: Date): Date | null {
  return due !== null && due > now ? due : null;
}

export interface ReminderDeps {
  db: Db;
  sms: SmsSender;
  log: { error: (obj: object, msg: string) => void };
}

/**
 * Sends every reminder that is due: an in-app notification to the account holder and an SMS to
 * the person coming. Returns how many bookings were reminded.
 *
 * Each reminder is claimed by one `UPDATE … SET remind_… = NULL WHERE remind_… <= now RETURNING`,
 * so it goes out at most once, after a restart or with two servers running (Postgres re-checks
 * the WHERE after waiting for a concurrent update; see docs/ENGINEERING-PRINCIPLES.md). Only
 * CONFIRMED bookings are reminded. The 24-hour reminder is not sent in the last 2 hours, where the
 * 2-hour one says the same thing; after downtime the customer gets one reminder, not two.
 *
 * The SMS is sent after the transaction commits and is not retried: a missed reminder is better
 * than the same reminder twice.
 */
export async function sendReminders(deps: ReminderDeps, now: Date): Promise<number> {
  const { db } = deps;
  const twoHoursOn = new Date(now.getTime() + REMINDERS.soon.hours * HOUR_MS);

  const claimed = await db.transaction(async (tx) => {
    const soon = await tx
      .update(bookings)
      .set({ remind2hAt: null, remind24hAt: null })
      .where(
        and(
          eq(bookings.status, 'CONFIRMED'),
          lte(bookings.remind2hAt, now),
          gt(bookings.startsAt, now),
        ),
      )
      .returning();
    const day = await tx
      .update(bookings)
      .set({ remind24hAt: null })
      .where(
        and(
          eq(bookings.status, 'CONFIRMED'),
          lte(bookings.remind24hAt, now),
          gt(bookings.startsAt, twoHoursOn),
        ),
      )
      .returning();
    // Due times that can no longer be sent: the booking ended up cancelled, declined, expired or
    // done, or its start went by while the server was down.
    await tx
      .update(bookings)
      .set({ remind24hAt: null, remind2hAt: null })
      .where(
        and(
          or(isNotNull(bookings.remind24hAt), isNotNull(bookings.remind2hAt)),
          or(
            and(ne(bookings.status, 'CONFIRMED'), ne(bookings.status, 'PENDING')),
            lte(bookings.startsAt, now),
            and(lte(bookings.remind24hAt, now), lte(bookings.startsAt, twoHoursOn)),
          ),
        ),
      );

    const all = [
      ...soon.map((b) => ({ b, kind: 'soon' as const })),
      ...day.map((b) => ({ b, kind: 'day' as const })),
    ];
    if (all.length === 0) return [];

    const details = await tx
      .select({
        id: bookings.id,
        business: businesses.name,
        area: businesses.location,
        service: services.name,
        holderName: users.name,
        holderPhone: users.phone,
      })
      .from(bookings)
      .innerJoin(businesses, eq(businesses.id, bookings.businessId))
      .innerJoin(services, eq(services.id, bookings.serviceId))
      .innerJoin(users, eq(users.id, bookings.customerId))
      .where(
        inArray(
          bookings.id,
          all.map(({ b }) => b.id),
        ),
      );
    const byId = new Map(details.map((d) => [d.id, d]));

    const messages: { bookingId: string; phone: string; text: string }[] = [];
    for (const { b, kind } of all) {
      const d = byId.get(b.id);
      if (!d) continue;
      const text = reminderText(b, d);
      await notify(
        tx,
        {
          userId: b.customerId,
          type: 'BOOKING_REMINDER',
          title: REMINDERS[kind].title(d.service),
          body: text.inApp,
          bookingId: b.id,
        },
        now,
      );
      messages.push({ bookingId: b.id, phone: b.guestPhone ?? d.holderPhone, text: text.sms });
    }
    return messages;
  });

  for (const m of claimed) {
    try {
      await deps.sms.sendText(m.phone, m.text);
    } catch (err) {
      deps.log.error({ err, bookingId: m.bookingId }, 'reminder SMS failed');
    }
  }
  return claimed.length;
}

function reminderText(
  b: Booking,
  d: { business: string; area: string; service: string; holderName: string | null },
): { inApp: string; sms: string } {
  const when = formatAddisDateTime(b.startsAt);
  const where = `${d.business}, ${d.area}`;
  const change = "Can't make it? Cancel or move it in the app so someone else can have the time.";
  const forGuest = b.guestName !== null;
  return {
    inApp: forGuest
      ? `${b.guestName ?? ''}'s ${d.service} at ${where} is on ${when}. Ref ${b.reference}. ${change}`
      : `Your ${d.service} at ${where} is on ${when}. Ref ${b.reference}. ${change}`,
    sms: forGuest
      ? `Reminder: ${d.service} at ${where}, ${when}. Ref ${b.reference}. Booked for you by ${d.holderName ?? 'a friend'}.`
      : `Reminder: ${d.service} at ${where}, ${when}. Ref ${b.reference}. ${change}`,
  };
}
