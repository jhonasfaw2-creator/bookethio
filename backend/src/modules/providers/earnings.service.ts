import { and, desc, eq, gte, isNull, lt, or } from 'drizzle-orm';
import type { AppDeps } from '../../app.js';
import { bookings, payments, refunds, services, users, type Business } from '../../db/schema.js';
import { addDays, addisDayStart, addisToday, addisWeekday } from '../../lib/clock-time.js';
import { santimToEtb } from '../../lib/money.js';
import type { EarningsQuery, EarningsResponse } from './schemas.js';

const WEEKDAYS = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/** A span of Addis dates, `from` inclusive and `to` exclusive. */
interface Span {
  label: string;
  from: string;
  to: string;
}

/** Monday to Sunday of the week holding [today], one bar a day. */
export function weekSpans(today: string): Span[] {
  const monday = addDays(today, -((addisWeekday(today) + 6) % 7));
  return WEEKDAYS.map((label, i) => ({
    label,
    from: addDays(monday, i),
    to: addDays(monday, i + 1),
  }));
}

/** The month holding [today] in four bars: 1–7, 8–14, 15–21 and 22 to the end. */
export function monthSpans(today: string): Span[] {
  const month = today.slice(0, 7);
  const first = `${month}-01`;
  const next = addDays(`${month}-28`, 4).slice(0, 7);
  const end = `${next}-01`;
  const last = Number(addDays(end, -1).slice(8, 10));
  const day = (d: number) => `${month}-${String(d).padStart(2, '0')}`;
  return [
    { label: '1–7', from: first, to: day(8) },
    { label: '8–14', from: day(8), to: day(15) },
    { label: '15–21', from: day(15), to: day(22) },
    { label: `22–${String(last)}`, from: day(22), to: end },
  ];
}

/**
 * What a business has earned from deposits: its share (the deposit less BOTA's fee) of every
 * deposit paid in the period, by the day it was paid in Addis Ababa. A deposit that was given
 * back is left out; one kept after a late cancel or a no-show counts. Money paid at the place
 * is not known here, so it is not counted.
 */
export class EarningsService {
  constructor(private readonly deps: AppDeps) {}

  private now(): Date {
    return this.deps.now?.() ?? new Date();
  }

  async summary(business: Business, query: EarningsQuery): Promise<EarningsResponse> {
    const today = addisToday(this.now());
    const spans = query.range === 'month' ? monthSpans(today) : weekSpans(today);
    const from = addisDayStart(spans[0]?.from ?? today);
    const to = addisDayStart(spans.at(-1)?.to ?? addDays(today, 1));

    const rows = await this.deps.db
      .select({
        bookingId: bookings.id,
        reference: bookings.reference,
        status: bookings.status,
        startsAt: bookings.startsAt,
        guestName: bookings.guestName,
        customerName: users.name,
        serviceName: services.name,
        paidAt: payments.paidAt,
        amountSantim: payments.amountSantim,
        feeSantim: payments.platformFeeSantim,
      })
      .from(payments)
      .innerJoin(bookings, eq(bookings.id, payments.bookingId))
      .innerJoin(services, eq(services.id, bookings.serviceId))
      .innerJoin(users, eq(users.id, bookings.customerId))
      .leftJoin(refunds, eq(refunds.paymentId, payments.id))
      .where(
        and(
          eq(bookings.businessId, business.id),
          eq(payments.status, 'SUCCEEDED'),
          gte(payments.paidAt, from),
          lt(payments.paidAt, to),
          // A refund that failed for good gave nothing back.
          or(isNull(refunds.id), eq(refunds.status, 'FAILED')),
        ),
      )
      .orderBy(desc(payments.paidAt), desc(payments.id));

    // Each deposit goes to the last span that started before it was paid.
    const starts = spans.map((s) => addisDayStart(s.from).getTime());
    const sums = spans.map(() => 0);
    for (const r of rows) {
      const paid = r.paidAt?.getTime() ?? 0;
      const i = starts.findLastIndex((start) => start <= paid);
      sums[Math.max(i, 0)] = (sums[Math.max(i, 0)] ?? 0) + r.amountSantim - r.feeSantim;
    }
    const total = sums.reduce((a, b) => a + b, 0);

    return {
      range: query.range,
      totalETB: santimToEtb(total),
      bars: spans.map((s, i) => ({
        label: s.label,
        from: s.from,
        amountETB: santimToEtb(sums[i] ?? 0),
      })),
      recent: rows.slice(0, 20).map((r) => ({
        bookingId: r.bookingId,
        reference: r.reference,
        customerName: r.guestName ?? r.customerName ?? 'Customer',
        serviceName: r.serviceName,
        status: r.status,
        startsAt: r.startsAt.toISOString(),
        paidAt: (r.paidAt ?? r.startsAt).toISOString(),
        shareETB: santimToEtb(r.amountSantim - r.feeSantim),
      })),
    };
  }
}
