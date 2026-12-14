import { and, inArray, eq } from 'drizzle-orm';
import type { Executor } from '../../db/client.js';
import {
  noShowDisputes,
  payments,
  refunds,
  type Booking,
  type DisputeStatus,
} from '../../db/schema.js';
import { santimToEtb } from '../../lib/money.js';
import type { CustomerBooking } from '../bookings/schemas.js';
import { isBeforeCancelWindow } from './deposit.js';

/** What a booking's payments add up to: paid or not, and its refund if any. */
export interface PaymentFacts {
  paidSantim: number;
  refund: { amountSantim: number; status: 'PENDING' | 'SUCCEEDED' | 'FAILED' } | null;
  /** The customer's no-show dispute, if they opened one. */
  dispute: DisputeStatus | null;
}

const NONE: PaymentFacts = { paidSantim: 0, refund: null, dispute: null };

/** How long after a no-show the customer may dispute it (decision 28). */
export const DISPUTE_HOURS = 24;

export const disputeDeadline = (noShowAt: Date) =>
  new Date(noShowAt.getTime() + DISPUTE_HOURS * 3_600_000);

/**
 * The payment facts of many bookings in one query. A duplicate payment that was refunded doesn't
 * count as paid, and its refund isn't the booking's refund.
 */
export async function paymentFacts(
  exec: Executor,
  bookingIds: string[],
): Promise<Map<string, PaymentFacts>> {
  const facts = new Map<string, PaymentFacts>();
  if (bookingIds.length === 0) return facts;
  const rows = await exec
    .select({
      bookingId: payments.bookingId,
      amount: payments.amountSantim,
      refundAmount: refunds.amountSantim,
      refundStatus: refunds.status,
      refundReason: refunds.reason,
    })
    .from(payments)
    .leftJoin(refunds, eq(refunds.paymentId, payments.id))
    .where(and(inArray(payments.bookingId, bookingIds), eq(payments.status, 'SUCCEEDED')));
  for (const r of rows) {
    if (r.bookingId === null) continue; // a gift, not a deposit
    const f = facts.get(r.bookingId) ?? { ...NONE };
    if (r.refundReason === 'DUPLICATE' || r.refundReason === 'LATE_PAYMENT') {
      if (r.refundReason === 'LATE_PAYMENT' && r.refundAmount !== null && r.refundStatus !== null) {
        f.refund = { amountSantim: r.refundAmount, status: r.refundStatus };
      }
    } else {
      f.paidSantim = r.amount;
      if (r.refundAmount !== null && r.refundStatus !== null) {
        f.refund = { amountSantim: r.refundAmount, status: r.refundStatus };
      }
    }
    facts.set(r.bookingId, f);
  }
  const disputes = await exec
    .select({ bookingId: noShowDisputes.bookingId, status: noShowDisputes.status })
    .from(noShowDisputes)
    .where(inArray(noShowDisputes.bookingId, bookingIds));
  for (const d of disputes) {
    const f = facts.get(d.bookingId) ?? { ...NONE };
    f.dispute = d.status;
    facts.set(d.bookingId, f);
  }
  return facts;
}

const REFUND_STATUS = { PENDING: 'pending', SUCCEEDED: 'done', FAILED: 'failed' } as const;
const DISPUTE_STATUS = { OPEN: 'open', REFUNDED: 'refunded', REJECTED: 'rejected' } as const;

/** A paid no-show: until when the customer may dispute it, and how their dispute went. */
function noShowView(b: Booking, f: PaymentFacts, paid: boolean, now: Date) {
  if (b.status !== 'NO_SHOW' || !b.noShowAt || f.paidSantim === 0) return null;
  const disputeBy = disputeDeadline(b.noShowAt);
  return {
    disputeBy: disputeBy.toISOString(),
    canDispute: paid && f.dispute === null && now < disputeBy,
    dispute: f.dispute ? DISPUTE_STATUS[f.dispute] : null,
  };
}

/** The deposit part of a customer's booking (decision 24). */
export function depositView(
  b: Booking,
  facts: PaymentFacts | undefined,
  now: Date,
): CustomerBooking['deposit'] {
  if (b.depositSantim === 0) return null;
  const f = facts ?? NONE;
  const paid = f.paidSantim > 0 && f.refund === null;
  const freeCancelUntil = new Date(b.startsAt.getTime() - b.cancelWindowHours * 3_600_000);
  return {
    amountETB: santimToEtb(b.depositSantim),
    payAtBusinessETB: santimToEtb(b.priceSantim - b.depositSantim),
    payBy: b.status === 'AWAITING_PAYMENT' ? (b.paymentDueBy?.toISOString() ?? null) : null,
    paid,
    freeCancelUntil: freeCancelUntil.toISOString(),
    canMove:
      paid &&
      b.status === 'CONFIRMED' &&
      b.moveCount < 1 &&
      isBeforeCancelWindow(b.startsAt, b.cancelWindowHours, now),
    refund: f.refund
      ? { amountETB: santimToEtb(f.refund.amountSantim), status: REFUND_STATUS[f.refund.status] }
      : null,
    noShow: noShowView(b, f, paid, now),
  };
}
