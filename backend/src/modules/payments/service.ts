import { activateGift } from '../gifts/service.js';
import { randomInt } from 'node:crypto';
import { and, asc, desc, eq, isNotNull, isNull, lte, or, sql } from 'drizzle-orm';
import type { AppDeps } from '../../app.js';
import type { Db, Executor, Tx } from '../../db/client.js';
import {
  bookings,
  businesses,
  payments,
  refunds,
  services,
  users,
  type Booking,
  type Business,
  type Gift,
  type Payment,
  type PaymentGatewayName,
  type Refund,
  type User,
} from '../../db/schema.js';
import { formatAddisDateTime } from '../../lib/clock-time.js';
import { isExclusionViolation } from '../../lib/db-errors.js';
import { AppError, badRequest, conflict } from '../../lib/errors.js';
import {
  GatewayError,
  newPaymentReference,
  type PaymentGateway,
  type PaymentGateways,
  type VerifyResult,
} from '../../lib/payments/gateway.js';
import { santimToEtb } from '../../lib/money.js';
import { freeSeatsAt } from '../bookings/availability.service.js';
import { bookingNotFound, lockBooking } from '../bookings/booking.service.js';
import { remindersDue } from '../bookings/reminders.js';
import { notify } from '../notifications/service.js';
import { platformFeeFor } from './deposit.js';

/** Payment companies refuse less than 1 ETB (Chapa v2: minimum 100 cents). */
export const MIN_REFUND_SANTIM = 100;
/** A checkout nobody finished is given up after two days. */
const GIVE_UP_AFTER_MS = 48 * 3_600_000;

type Log = Pick<Console, 'error' | 'warn'> | { error: (o: unknown, m?: string) => void };

const paymentUnavailable = () =>
  new AppError(502, 'PAYMENT_UNAVAILABLE', "Payment isn't available right now. Please try again.");
const holdEnded = () =>
  conflict('PAYMENT_TIME_OVER', 'The time to pay for this booking is over. Please book again.');

export const gatewayNames = (gateways: PaymentGateways | undefined): PaymentGatewayName[] =>
  gateways ? [...gateways.keys()] : [];

/** Payments are on when at least one payment company is configured. */
export const paymentsOn = (gateways: PaymentGateways | undefined): gateways is PaymentGateways =>
  gateways !== undefined && gateways.size > 0;

/** The deposit actually paid for a booking: its earliest successful payment not refunded. */
export async function paidPaymentOf(exec: Executor, bookingId: string): Promise<Payment | null> {
  const [row] = await exec
    .select({ payment: payments })
    .from(payments)
    .leftJoin(refunds, eq(refunds.paymentId, payments.id))
    .where(
      and(eq(payments.bookingId, bookingId), eq(payments.status, 'SUCCEEDED'), isNull(refunds.id)),
    )
    .orderBy(asc(payments.paidAt))
    .limit(1);
  return row?.payment ?? null;
}

/**
 * Writes a refund in the caller's transaction; a job sends it to the payment company afterwards
 * (decision 25). One refund per payment; less than 1 ETB isn't sent. Returns the amount queued.
 */
/**
 * Everything the customer paid, the company's fee on top included: what goes back when the
 * customer is not at fault (business cancels, double or late payment). BOTA bears the fee.
 */
export const fullRefundOf = (payment: Payment) => payment.amountSantim + payment.customerFeeSantim;

export async function queueRefund(
  exec: Executor,
  payment: Payment,
  amountSantim: number,
  reason: Refund['reason'],
  now: Date,
): Promise<number> {
  if (amountSantim < MIN_REFUND_SANTIM) return 0;
  const inserted = await exec
    .insert(refunds)
    .values({ paymentId: payment.id, amountSantim, reason, createdAt: now, updatedAt: now })
    .onConflictDoNothing()
    .returning({ id: refunds.id });
  return inserted.length > 0 ? amountSantim : 0;
}

const etb = (santim: number) => `ETB ${santimToEtb(santim).toLocaleString('en-US')}`;

export interface CheckoutResponse {
  checkoutUrl: string;
  amountETB: number;
  payBy: string;
}

/** Paying a booking's deposit (decision 25). */
export class PaymentService {
  constructor(
    private readonly deps: AppDeps,
    private readonly log?: Log,
  ) {}

  private now(): Date {
    return this.deps.now?.() ?? new Date();
  }

  private gateway(name: PaymentGatewayName): PaymentGateway {
    const g = this.deps.payments?.get(name);
    if (!g) throw badRequest('PAYMENT_METHOD_UNAVAILABLE', 'That way of paying is not available.');
    return g;
  }

  private urls(merchantReference: string, gateway: PaymentGatewayName) {
    const base = this.deps.config.payments.publicBaseUrl ?? '';
    return {
      returnUrl: `${base}/payments/return?ref=${merchantReference}`,
      callbackUrl: `${base}/payments/webhooks/${gateway.toLowerCase()}`,
    };
  }

  /**
   * Starts (or resumes) paying a held booking with one company and returns where to send the
   * customer. Calling it again returns the same checkout; the company sees the same idempotency
   * key, so it is never created twice.
   */
  async startCheckout(
    customer: User,
    bookingId: string,
    gatewayName: PaymentGatewayName,
  ): Promise<CheckoutResponse> {
    const now = this.now();
    const gateway = this.gateway(gatewayName);
    const { payment, booking, business, serviceName } = await this.deps.db.transaction(
      async (tx) => {
        const row = await lockBooking(tx, bookingId, { customerId: customer.id });
        if (row.booking.status !== 'AWAITING_PAYMENT') {
          throw conflict('NOTHING_TO_PAY', 'This booking has nothing to pay.');
        }
        if (!row.booking.paymentDueBy || row.booking.paymentDueBy <= now) throw holdEnded();
        const [open] = await tx
          .select()
          .from(payments)
          .where(
            and(
              eq(payments.bookingId, bookingId),
              eq(payments.gateway, gatewayName),
              eq(payments.status, 'PENDING'),
            ),
          )
          .orderBy(desc(payments.createdAt))
          .limit(1);
        const depositSantim = row.booking.depositSantim;
        const platformFeeSantim = platformFeeFor(
          depositSantim,
          this.deps.config.payments.platformFeePercent,
        );
        // Split companies pay the business's share straight to its account, when it has one.
        // Otherwise BOTA receives it all and owes the business its share (decision 27).
        const splitSantim =
          gateway.settlement === 'SPLIT' && row.business.chapaSubaccountRef
            ? depositSantim - platformFeeSantim
            : 0;
        const p =
          open ??
          (await tx
            .insert(payments)
            .values({
              bookingId,
              gateway: gatewayName,
              merchantReference: newPaymentReference('P', randomInt),
              amountSantim: depositSantim,
              platformFeeSantim,
              splitSantim,
              createdAt: now,
              updatedAt: now,
            })
            .returning()
            .then((r) => r[0]));
        if (!p) throw new Error('payment insert returned nothing');
        return {
          payment: p,
          booking: row.booking,
          business: row.business,
          serviceName: row.service.name,
        };
      },
    );
    const payBy = (booking.paymentDueBy ?? now).toISOString();
    if (payment.checkoutUrl) {
      return {
        checkoutUrl: payment.checkoutUrl,
        amountETB: santimToEtb(payment.amountSantim),
        payBy,
      };
    }

    try {
      const checkout = await gateway.createCheckout({
        merchantReference: payment.merchantReference,
        amountSantim: payment.amountSantim,
        idempotencyKey: payment.id,
        customer: { name: customer.name, phone: customer.phone },
        title: business.name.slice(0, 50),
        description: `Deposit for ${serviceName} on ${formatAddisDateTime(booking.startsAt)}`,
        ...this.urls(payment.merchantReference, gatewayName),
        ...(payment.splitSantim > 0 && business.chapaSubaccountRef
          ? {
              split: {
                subaccountReference: business.chapaSubaccountRef,
                amountSantim: payment.splitSantim,
              },
            }
          : {}),
      });
      await this.deps.db
        .update(payments)
        .set({
          checkoutUrl: checkout.checkoutUrl,
          gatewayReference: checkout.gatewayReference,
          expiresAt: checkout.expiresAt,
          updatedAt: now,
        })
        .where(eq(payments.id, payment.id));
      return {
        checkoutUrl: checkout.checkoutUrl,
        amountETB: santimToEtb(payment.amountSantim),
        payBy,
      };
    } catch (err) {
      if (err instanceof GatewayError) {
        this.log?.error({ err, gateway: gatewayName }, 'checkout failed');
        // Not retryable: this try is dead. Retryable: the next call reuses the row and key.
        if (!err.retryable) {
          await this.deps.db
            .update(payments)
            .set({ status: 'FAILED', updatedAt: now })
            .where(eq(payments.id, payment.id));
        }
        throw paymentUnavailable();
      }
      throw err;
    }
  }

  /**
   * Starts paying for a gift: the whole amount, the business's share split straight to its
   * payout account (gifts are only sold where one is set up), BOTA's share kept.
   */
  async startGiftCheckout(
    buyer: User,
    gift: Gift,
    business: Business,
    gatewayName: PaymentGatewayName,
  ): Promise<CheckoutResponse> {
    const now = this.now();
    const gateway = this.gateway(gatewayName);
    const platformFeeSantim = platformFeeFor(
      gift.amountSantim,
      this.deps.config.payments.platformFeePercent,
    );
    const splitSantim =
      gateway.settlement === 'SPLIT' && business.chapaSubaccountRef
        ? gift.amountSantim - platformFeeSantim
        : 0;
    const [payment] = await this.deps.db
      .insert(payments)
      .values({
        giftId: gift.id,
        gateway: gatewayName,
        merchantReference: newPaymentReference('P', randomInt),
        amountSantim: gift.amountSantim,
        platformFeeSantim,
        splitSantim,
        createdAt: now,
        updatedAt: now,
      })
      .returning();
    if (!payment) throw new Error('payment insert returned nothing');
    try {
      const checkout = await gateway.createCheckout({
        merchantReference: payment.merchantReference,
        amountSantim: payment.amountSantim,
        idempotencyKey: payment.id,
        customer: { name: buyer.name, phone: buyer.phone },
        title: business.name.slice(0, 50),
        description: `Gift for ${gift.recipientName}`,
        ...this.urls(payment.merchantReference, gatewayName),
        ...(splitSantim > 0 && business.chapaSubaccountRef
          ? {
              split: {
                subaccountReference: business.chapaSubaccountRef,
                amountSantim: splitSantim,
              },
            }
          : {}),
      });
      await this.deps.db
        .update(payments)
        .set({
          checkoutUrl: checkout.checkoutUrl,
          gatewayReference: checkout.gatewayReference,
          expiresAt: checkout.expiresAt,
          updatedAt: now,
        })
        .where(eq(payments.id, payment.id));
      return {
        checkoutUrl: checkout.checkoutUrl,
        amountETB: santimToEtb(payment.amountSantim),
        payBy: (checkout.expiresAt ?? new Date(now.getTime() + 3_600_000)).toISOString(),
      };
    } catch (err) {
      if (err instanceof GatewayError) {
        this.log?.error({ err, gateway: gatewayName }, 'gift checkout failed');
        await this.deps.db
          .update(payments)
          .set({ status: 'FAILED', updatedAt: now })
          .where(eq(payments.id, payment.id));
        throw paymentUnavailable();
      }
      throw err;
    }
  }

  /** Asks the companies about a gift's open payments now (the app's return). */
  async checkGift(giftId: string): Promise<void> {
    const open = await this.deps.db
      .select()
      .from(payments)
      .where(and(eq(payments.giftId, giftId), eq(payments.status, 'PENDING')));
    for (const p of open) await this.check(p);
  }

  /** Asks the companies about a booking's open payments now (the app's return; decision 25). */
  async checkBooking(customer: User, bookingId: string): Promise<void> {
    const { booking } = await lockBooking(this.deps.db, bookingId, { customerId: customer.id });
    const open = await this.deps.db
      .select()
      .from(payments)
      .where(and(eq(payments.bookingId, booking.id), eq(payments.status, 'PENDING')));
    for (const p of open) await this.check(p);
  }

  /**
   * The company's return page and webhook only give us a reference, ours or theirs: ask about
   * that payment. A payment marked failed or expired is asked again, since money that arrives
   * late must still confirm the booking or go back.
   */
  async checkByReference(reference: string, gateway?: PaymentGatewayName): Promise<Payment | null> {
    const [p] = await this.deps.db
      .select()
      .from(payments)
      .where(
        and(
          or(eq(payments.merchantReference, reference), eq(payments.gatewayReference, reference)),
          gateway ? eq(payments.gateway, gateway) : undefined,
        ),
      )
      .limit(1);
    if (!p) return null;
    if (p.status !== 'SUCCEEDED') await this.check(p);
    const [after] = await this.deps.db.select().from(payments).where(eq(payments.id, p.id));
    return after ?? null;
  }

  /** Asks one payment's company how it went, and records the answer. */
  async check(payment: Payment): Promise<void> {
    const gateway = this.deps.payments?.get(payment.gateway);
    if (!gateway || !payment.checkoutUrl) return;
    let result: VerifyResult;
    try {
      result = await gateway.verify(payment);
    } catch (err) {
      this.log?.error({ err, payment: payment.id }, 'payment check failed');
      return;
    }
    await this.settle(payment.id, result);
  }

  /**
   * Records what the company said. Confirming locks the payment row first, so two calls at once
   * (webhook and return page) confirm once (Stripe: fulfil only once per payment).
   */
  async settle(paymentId: string, result: VerifyResult): Promise<void> {
    if (result.status === 'PENDING') return;
    const now = this.now();
    await this.deps.db.transaction(async (tx) => {
      const [payment] = await tx
        .select()
        .from(payments)
        .where(eq(payments.id, paymentId))
        .for('update');
      if (!payment || payment.status === 'SUCCEEDED') return;

      if (result.status === 'FAILED') {
        if (payment.status === 'FAILED') return;
        await tx
          .update(payments)
          .set({ status: 'FAILED', updatedAt: now })
          .where(eq(payments.id, payment.id));
        return;
      }
      // The company's fee is either taken from the deposit (we receive less: our cost) or added
      // on top for the customer (Chapa's default: `amount` = deposit + `service_fee`; seen in
      // Chapa test mode 2026-12-11). Only a fee we bear is ours to keep back on a refund.
      const feeOnTop = result.amountSantim - result.feeSantim === payment.amountSantim;
      if (result.amountSantim !== payment.amountSantim && !feeOnTop) {
        // Never confirm on a different amount; leave it for a person to look at.
        this.log?.error(
          { payment: payment.id, expected: payment.amountSantim, got: result.amountSantim },
          'payment amount mismatch',
        );
        return;
      }
      const [paid] = await tx
        .update(payments)
        .set({
          status: 'SUCCEEDED',
          paidAt: now,
          gatewayFeeSantim: feeOnTop ? 0 : result.feeSantim,
          customerFeeSantim: feeOnTop ? result.feeSantim : 0,
          gatewayReference: result.gatewayReference ?? payment.gatewayReference,
          updatedAt: now,
        })
        .where(eq(payments.id, payment.id))
        .returning();
      if (!paid) return;
      await this.applyPaid(tx, paid, now);
    });
  }

  /** What a successful payment does: activates its gift, or confirms its booking. */
  private async applyPaid(tx: Tx, payment: Payment, now: Date): Promise<void> {
    if (payment.giftId !== null) {
      await activateGift(tx, payment.giftId, now, this.deps.sms, this.log);
      return;
    }
    if (payment.bookingId === null) return;
    const [row] = await tx
      .select({ booking: bookings, business: businesses, service: services, customer: users })
      .from(bookings)
      .innerJoin(businesses, eq(businesses.id, bookings.businessId))
      .innerJoin(services, eq(services.id, bookings.serviceId))
      .innerJoin(users, eq(users.id, bookings.customerId))
      .where(eq(bookings.id, payment.bookingId))
      .for('update', { of: bookings });
    if (!row) throw bookingNotFound();
    const { booking, business, service, customer } = row;

    // Another payment already paid this booking: give this one back.
    const earlier = await paidPaymentOf(tx, booking.id);
    if (earlier && earlier.id !== payment.id) {
      await this.refundAndTell(tx, payment, booking, 'DUPLICATE', now);
      return;
    }

    if (booking.status === 'AWAITING_PAYMENT') {
      await this.confirm(tx, booking, business, service.name, customer, now);
      return;
    }
    // Paid after the hold ended: keep the booking if the time is still free.
    if (booking.status === 'EXPIRED' && booking.startsAt > now) {
      const [seat] = await freeSeatsAt(
        tx,
        business,
        booking.startsAt,
        booking.endsAt,
        booking.id,
        booking.partySize,
      );
      if (seat !== undefined) {
        try {
          await tx.transaction(async (sp) => {
            await sp.update(bookings).set({ seat }).where(eq(bookings.id, booking.id));
            await this.confirm(sp, { ...booking, seat }, business, service.name, customer, now);
          });
          return;
        } catch (err) {
          if (!isExclusionViolation(err, 'bookings_no_overlap')) throw err;
        }
      }
    }
    await this.refundAndTell(tx, payment, booking, 'LATE_PAYMENT', now);
  }

  private async confirm(
    tx: Executor,
    booking: Booking,
    business: Business,
    serviceName: string,
    customer: User,
    now: Date,
  ): Promise<void> {
    await tx
      .update(bookings)
      .set({
        status: 'CONFIRMED',
        paymentDueBy: null,
        ...remindersDue(booking.startsAt, now),
        updatedAt: now,
      })
      .where(eq(bookings.id, booking.id));
    const when = formatAddisDateTime(booking.startsAt);
    const who = booking.guestName
      ? `${booking.guestName} (booked by ${customer.name ?? 'a customer'})`
      : (customer.name ?? 'A customer');
    await notify(
      tx,
      {
        userId: business.ownerId,
        type: 'BOOKING_REQUESTED',
        title: 'New booking',
        body: `${who} booked ${serviceName} for ${when} and paid the ${etb(booking.depositSantim)} deposit.`,
        bookingId: booking.id,
      },
      now,
    );
    await notify(
      tx,
      {
        userId: customer.id,
        type: 'BOOKING_CONFIRMED',
        title: 'Booking confirmed',
        body: `Your ${serviceName} at ${business.name} on ${when} is confirmed. Deposit paid: ${etb(booking.depositSantim)}.`,
        bookingId: booking.id,
      },
      now,
    );
  }

  private async refundAndTell(
    tx: Tx,
    payment: Payment,
    booking: Booking,
    reason: 'LATE_PAYMENT' | 'DUPLICATE',
    now: Date,
  ): Promise<void> {
    const amount = await queueRefund(tx, payment, fullRefundOf(payment), reason, now);
    if (amount === 0) return;
    await notify(
      tx,
      {
        userId: booking.customerId,
        type: 'PAYMENT_REFUNDED',
        title: 'Payment returned',
        body:
          reason === 'DUPLICATE'
            ? `This booking was already paid, so your second payment of ${etb(amount)} is on its way back.`
            : `Your payment came after the time to pay ended and the time was no longer free, so ${etb(amount)} is on its way back.`,
        bookingId: booking.id,
      },
      now,
    );
  }
}

// ── Jobs ─────────────────────────────────────────────────────────────────────

/**
 * Asks the companies about payments still open (webhooks can be late or lost), and gives up on
 * checkouts older than two days. Returns how many were asked.
 */
export async function checkPayments(
  deps: AppDeps & { log?: Log },
  now: Date,
  batch = 50,
): Promise<number> {
  const service = new PaymentService({ ...deps, now: () => now }, deps.log);
  await deps.db
    .update(payments)
    .set({ status: 'EXPIRED', updatedAt: now })
    .where(
      and(
        eq(payments.status, 'PENDING'),
        lte(payments.createdAt, new Date(now.getTime() - GIVE_UP_AFTER_MS)),
      ),
    );
  const open = await deps.db
    .select()
    .from(payments)
    .where(and(eq(payments.status, 'PENDING'), sql`${payments.checkoutUrl} is not null`))
    .orderBy(asc(payments.updatedAt))
    .limit(batch);
  for (const p of open) {
    await service.check(p);
    await deps.db
      .update(payments)
      .set({ updatedAt: now })
      .where(and(eq(payments.id, p.id), eq(payments.status, 'PENDING')));
  }
  return open.length;
}

/**
 * Releases times whose deposit wasn't paid in time. Their open checkouts stay open: if the
 * customer still pays, `checkPayments` confirms the booking or refunds (decision 25).
 */
export async function releaseUnpaid(deps: { db: Db }, now: Date): Promise<number> {
  const released = await deps.db
    .update(bookings)
    .set({ status: 'EXPIRED', paymentDueBy: null, updatedAt: now })
    .where(and(eq(bookings.status, 'AWAITING_PAYMENT'), lte(bookings.paymentDueBy, now)))
    .returning({ id: bookings.id });
  return released.length;
}

/** Waits attempts² minutes after the last try, so a company that is down is not hammered. */
const retryDue = (now: Date) =>
  sql`${refunds.updatedAt} <= ${now.toISOString()}::timestamptz - make_interval(mins => ${refunds.attempts} * ${refunds.attempts})`;

/** Most tries for one refund before a person has to look at it. */
export const MAX_REFUND_ATTEMPTS = 8;

/**
 * Sends waiting refunds to the payment companies (the outbox of decision 22). A refund is claimed
 * with SKIP LOCKED, its try counted, then sent with its own id as the idempotency key, so a crash
 * or a second server never refunds twice. Waits longer after each failed try.
 */
export async function sendRefunds(
  deps: { db: Db; payments?: PaymentGateways; log?: Log },
  now: Date,
  batch = 20,
): Promise<number> {
  const claimed = await deps.db.transaction(async (tx) => {
    const due = await tx
      .select({ refund: refunds, payment: payments })
      .from(refunds)
      .innerJoin(payments, eq(payments.id, refunds.paymentId))
      .where(and(eq(refunds.status, 'PENDING'), isNull(refunds.sentAt), retryDue(now)))
      .orderBy(asc(refunds.createdAt))
      .limit(batch)
      .for('update', { of: refunds, skipLocked: true });
    for (const { refund } of due) {
      await tx
        .update(refunds)
        .set({ attempts: refund.attempts + 1, updatedAt: now })
        .where(eq(refunds.id, refund.id));
    }
    return due;
  });

  let sent = 0;
  for (const { refund, payment } of claimed) {
    const gateway = deps.payments?.get(payment.gateway);
    if (!gateway) continue;
    try {
      const result = await gateway.refund({
        idempotencyKey: refund.id,
        refundReference: `R${refund.id.replace(/-/g, '').slice(0, 19).toUpperCase()}`,
        payment,
        amountSantim: refund.amountSantim,
        reason: refund.reason,
      });
      await deps.db
        .update(refunds)
        .set({
          status: result.status,
          gatewayReference: result.gatewayReference,
          lastError: result.status === 'FAILED' ? 'refused by the payment company' : null,
          sentAt: now,
          // A refund the company is still working on is asked about again from the start.
          ...(result.status === 'PENDING' ? { attempts: 0 } : {}),
          updatedAt: now,
        })
        .where(eq(refunds.id, refund.id));
      sent++;
    } catch (err) {
      const message = err instanceof Error ? err.message : String(err);
      const giveUp =
        (err instanceof GatewayError && !err.retryable) ||
        refund.attempts + 1 >= MAX_REFUND_ATTEMPTS;
      deps.log?.error({ err, refund: refund.id }, 'refund failed');
      await deps.db
        .update(refunds)
        .set({
          status: giveUp ? 'FAILED' : 'PENDING',
          lastError: message.slice(0, 500),
          updatedAt: now,
        })
        .where(eq(refunds.id, refund.id));
    }
  }
  return sent;
}

/** How long a sent refund may stay unfinished at the company before a person looks at it. */
export const REFUND_SETTLE_DAYS = 14;

/**
 * Asks the companies about refunds they accepted but had not finished (Chapa refunds start as
 * PENDING). Also run when a refund webhook arrives, with `paymentId` set.
 */
export async function checkSentRefunds(
  deps: { db: Db; payments?: PaymentGateways; log?: Log },
  now: Date,
  options: { batch?: number; paymentId?: string } = {},
): Promise<number> {
  const due = await deps.db
    .select({ refund: refunds, payment: payments })
    .from(refunds)
    .innerJoin(payments, eq(payments.id, refunds.paymentId))
    .where(
      and(
        eq(refunds.status, 'PENDING'),
        isNotNull(refunds.sentAt),
        isNotNull(refunds.gatewayReference),
        options.paymentId ? eq(refunds.paymentId, options.paymentId) : retryDue(now),
      ),
    )
    .orderBy(asc(refunds.updatedAt))
    .limit(options.batch ?? 20);

  let finished = 0;
  for (const { refund, payment } of due) {
    const gateway = deps.payments?.get(payment.gateway);
    if (!gateway?.verifyRefund || !refund.gatewayReference) continue;
    let status: 'SUCCEEDED' | 'PENDING' | 'FAILED';
    let lastError: string | null = null;
    try {
      ({ status } = await gateway.verifyRefund(refund.gatewayReference));
      if (status === 'FAILED') lastError = 'the payment company could not finish the refund';
    } catch (err) {
      deps.log?.error({ err, refund: refund.id }, 'refund check failed');
      status = 'PENDING';
      lastError = err instanceof Error ? err.message.slice(0, 500) : String(err);
    }
    const sentAt = refund.sentAt ?? now;
    if (
      status === 'PENDING' &&
      now.getTime() - sentAt.getTime() > REFUND_SETTLE_DAYS * 86_400_000
    ) {
      status = 'FAILED';
      lastError = `not finished after ${String(REFUND_SETTLE_DAYS)} days`;
    }
    await deps.db
      .update(refunds)
      .set({
        status,
        lastError,
        attempts: Math.min(refund.attempts + 1, 12),
        updatedAt: now,
      })
      .where(and(eq(refunds.id, refund.id), eq(refunds.status, 'PENDING')));
    if (status !== 'PENDING') finished++;
  }
  return finished;
}
