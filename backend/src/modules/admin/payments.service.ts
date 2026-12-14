import { and, desc, eq, inArray, sql, type SQL } from 'drizzle-orm';
import type { AppDeps } from '../../app.js';
import type { Executor } from '../../db/client.js';
import {
  bookings,
  businesses,
  businessPayouts,
  noShowDisputes,
  payments,
  refunds,
  services,
  users,
  type DisputeStatus,
  type Refund,
  type RefundStatus,
  type User,
} from '../../db/schema.js';
import { formatAddisDateTime } from '../../lib/clock-time.js';
import { badRequest, conflict, notFound } from '../../lib/errors.js';
import { containsAny } from '../../lib/like.js';
import { etbToSantim, santimToEtb } from '../../lib/money.js';
import { isUuid } from '../../lib/uuid.js';
import { notify } from '../notifications/service.js';
import { fullRefundOf, paidPaymentOf, queueRefund } from '../payments/service.js';
import { DISPUTE_HOURS } from '../payments/views.js';
import { recordAudit } from './audit.js';
import type {
  AdminDisputeResponse,
  AdminPaymentResponse,
  AdminRefundResponse,
  PaymentsQuery,
} from './schemas.js';

const etbText = (santim: number) => `ETB ${santimToEtb(santim).toLocaleString('en-US')}`;
const refundNotFound = () => notFound('Refund not found');
const disputeNotFound = () => notFound('Dispute not found');

function refundView(r: Refund) {
  return {
    id: r.id,
    amountETB: santimToEtb(r.amountSantim),
    reason: r.reason,
    status: r.status,
    attempts: r.attempts,
    lastError: r.lastError,
    resolvedNote: r.resolvedNote,
    createdAt: r.createdAt.toISOString(),
  };
}

/**
 * Money that needs a person (decision 28): every payment, refunds the payment company would not
 * finish, no-show disputes, and deposits BOTA holds for businesses without a Chapa subaccount.
 * Every change is written to the audit log in the same transaction.
 */
export class AdminPaymentsService {
  constructor(private readonly deps: AppDeps) {}

  private now(): Date {
    return this.deps.now?.() ?? new Date();
  }

  async listPayments(query: PaymentsQuery): Promise<AdminPaymentResponse[]> {
    const filters: SQL[] = [];
    if (query.status) filters.push(eq(payments.status, query.status));
    if (query.q) {
      filters.push(
        containsAny(query.q, [
          bookings.reference,
          payments.merchantReference,
          users.name,
          businesses.name,
        ]),
      );
    }
    const rows = await this.deps.db
      .select({
        payment: payments,
        refund: refunds,
        reference: bookings.reference,
        bookingId: bookings.id,
        businessName: businesses.name,
        customerName: users.name,
      })
      .from(payments)
      .innerJoin(bookings, eq(bookings.id, payments.bookingId))
      .innerJoin(businesses, eq(businesses.id, bookings.businessId))
      .innerJoin(users, eq(users.id, bookings.customerId))
      .leftJoin(refunds, eq(refunds.paymentId, payments.id))
      .where(and(...filters))
      .orderBy(desc(payments.createdAt), desc(payments.id))
      .limit(query.limit)
      .offset(query.offset);
    return rows.map(({ payment: p, refund, reference, bookingId, businessName, customerName }) => ({
      id: p.id,
      bookingId,
      bookingReference: reference,
      businessName,
      customerName: customerName ?? '',
      gateway: p.gateway,
      merchantReference: p.merchantReference,
      status: p.status,
      amountETB: santimToEtb(p.amountSantim),
      customerFeeETB: santimToEtb(p.customerFeeSantim),
      platformFeeETB: santimToEtb(p.platformFeeSantim),
      splitETB: santimToEtb(p.splitSantim),
      paidAt: p.paidAt?.toISOString() ?? null,
      createdAt: p.createdAt.toISOString(),
      refund: refund ? refundView(refund) : null,
    }));
  }

  async listRefunds(status: RefundStatus, ids?: string[]): Promise<AdminRefundResponse[]> {
    const rows = await this.deps.db
      .select({
        refund: refunds,
        bookingId: bookings.id,
        reference: bookings.reference,
        gateway: payments.gateway,
        businessName: businesses.name,
        customer: users,
      })
      .from(refunds)
      .innerJoin(payments, eq(payments.id, refunds.paymentId))
      .innerJoin(bookings, eq(bookings.id, payments.bookingId))
      .innerJoin(businesses, eq(businesses.id, bookings.businessId))
      .innerJoin(users, eq(users.id, bookings.customerId))
      .where(ids ? inArray(refunds.id, ids) : eq(refunds.status, status))
      .orderBy(desc(refunds.updatedAt), desc(refunds.id))
      .limit(200);
    return rows.map((r) => ({
      ...refundView(r.refund),
      bookingId: r.bookingId,
      bookingReference: r.reference,
      businessName: r.businessName,
      customerName: r.customer.name ?? '',
      customerPhone: r.customer.phone,
      gateway: r.gateway,
    }));
  }

  private async oneRefund(id: string): Promise<AdminRefundResponse> {
    const [row] = await this.listRefunds('FAILED', [id]);
    if (!row) throw refundNotFound();
    return row;
  }

  /**
   * Tries a failed refund again. One the company accepted is asked about again (with another 14
   * days to finish); one it never took is sent again by the refund job.
   */
  async retryRefund(admin: User, id: string): Promise<AdminRefundResponse> {
    if (!isUuid(id)) throw refundNotFound();
    const now = this.now();
    await this.deps.db.transaction(async (tx) => {
      const [refund] = await tx.select().from(refunds).where(eq(refunds.id, id)).for('update');
      if (!refund) throw refundNotFound();
      if (refund.status !== 'FAILED') {
        throw conflict('REFUND_NOT_FAILED', 'Only a failed refund can be tried again.');
      }
      const accepted = refund.sentAt !== null && refund.gatewayReference !== null;
      await tx
        .update(refunds)
        .set({
          status: 'PENDING',
          attempts: 0,
          lastError: null,
          sentAt: accepted ? now : null,
          ...(accepted ? {} : { gatewayReference: null }),
          updatedAt: now,
        })
        .where(eq(refunds.id, id));
      await recordAudit(
        tx,
        {
          adminId: admin.id,
          action: 'REFUND_RETRIED',
          entityType: 'REFUND',
          entityId: id,
          details: { how: accepted ? 'check' : 'resend' },
        },
        now,
      );
    });
    return this.oneRefund(id);
  }

  /** Marks a failed refund as done outside the app (a bank or telebirr transfer by hand). */
  async resolveRefund(admin: User, id: string, note: string): Promise<AdminRefundResponse> {
    if (!isUuid(id)) throw refundNotFound();
    const now = this.now();
    await this.deps.db.transaction(async (tx) => {
      const [refund] = await tx.select().from(refunds).where(eq(refunds.id, id)).for('update');
      if (!refund) throw refundNotFound();
      if (refund.status !== 'FAILED') {
        throw conflict('REFUND_NOT_FAILED', 'Only a failed refund can be settled by hand.');
      }
      await tx
        .update(refunds)
        .set({
          status: 'SUCCEEDED',
          resolvedBy: admin.id,
          resolvedNote: note,
          lastError: null,
          updatedAt: now,
        })
        .where(eq(refunds.id, id));
      await recordAudit(
        tx,
        { adminId: admin.id, action: 'REFUND_RESOLVED', entityType: 'REFUND', entityId: id },
        now,
      );
    });
    return this.oneRefund(id);
  }

  async listDisputes(status: DisputeStatus, ids?: string[]): Promise<AdminDisputeResponse[]> {
    const rows = await this.deps.db
      .select({
        dispute: noShowDisputes,
        booking: bookings,
        businessName: businesses.name,
        businessPhone: businesses.phone,
        serviceName: services.name,
        customer: users,
      })
      .from(noShowDisputes)
      .innerJoin(bookings, eq(bookings.id, noShowDisputes.bookingId))
      .innerJoin(businesses, eq(businesses.id, bookings.businessId))
      .innerJoin(services, eq(services.id, bookings.serviceId))
      .innerJoin(users, eq(users.id, bookings.customerId))
      .where(ids ? inArray(noShowDisputes.id, ids) : eq(noShowDisputes.status, status))
      .orderBy(desc(noShowDisputes.createdAt), desc(noShowDisputes.id))
      .limit(200);
    const paid = await this.deps.db
      .select({ bookingId: payments.bookingId, amount: payments.amountSantim })
      .from(payments)
      .where(
        and(
          inArray(
            payments.bookingId,
            rows.map((r) => r.booking.id),
          ),
          eq(payments.status, 'SUCCEEDED'),
        ),
      );
    const deposit = new Map(paid.map((p) => [p.bookingId, p.amount]));
    return rows.map(({ dispute: d, booking: b, ...r }) => ({
      id: d.id,
      bookingId: b.id,
      bookingReference: b.reference,
      businessName: r.businessName,
      businessPhone: r.businessPhone,
      customerName: r.customer.name ?? '',
      customerPhone: r.customer.phone,
      serviceName: r.serviceName,
      scheduledAt: b.startsAt.toISOString(),
      noShowAt: b.noShowAt?.toISOString() ?? null,
      depositETB: santimToEtb(deposit.get(b.id) ?? 0),
      reason: d.reason,
      status: d.status,
      decisionNote: d.decisionNote,
      createdAt: d.createdAt.toISOString(),
      decidedAt: d.decidedAt?.toISOString() ?? null,
    }));
  }

  /**
   * Decides a no-show dispute. Refunding returns everything the customer paid, fee included,
   * like a business cancel; either way both sides are told why.
   */
  async decideDispute(
    admin: User,
    id: string,
    decision: { refund: boolean; note: string },
  ): Promise<AdminDisputeResponse> {
    if (!isUuid(id)) throw disputeNotFound();
    const now = this.now();
    await this.deps.db.transaction(async (tx) => {
      const [row] = await tx
        .select({ dispute: noShowDisputes, booking: bookings, business: businesses })
        .from(noShowDisputes)
        .innerJoin(bookings, eq(bookings.id, noShowDisputes.bookingId))
        .innerJoin(businesses, eq(businesses.id, bookings.businessId))
        .where(eq(noShowDisputes.id, id))
        .for('update', { of: noShowDisputes });
      if (!row) throw disputeNotFound();
      const { dispute, booking, business } = row;
      if (dispute.status !== 'OPEN') {
        throw conflict('DISPUTE_DECIDED', 'This dispute was already decided.');
      }
      let refunded = 0;
      if (decision.refund) {
        const paid = await paidPaymentOf(tx, booking.id);
        if (paid)
          refunded = await queueRefund(tx, paid, fullRefundOf(paid), 'NO_SHOW_DISPUTE', now);
      }
      await tx
        .update(noShowDisputes)
        .set({
          status: decision.refund ? 'REFUNDED' : 'REJECTED',
          decidedBy: admin.id,
          decidedAt: now,
          decisionNote: decision.note,
          updatedAt: now,
        })
        .where(eq(noShowDisputes.id, id));
      const when = formatAddisDateTime(booking.startsAt);
      const outcome = decision.refund
        ? {
            customer: `We agreed with you about ${booking.reference} on ${when}.${refunded > 0 ? ` Your ${etbText(refunded)} is on its way back.` : ''} ${decision.note}`,
            business: `${booking.reference} on ${when}: we agreed with the customer, so the deposit goes back to them. ${decision.note}`,
          }
        : {
            customer: `We looked at ${booking.reference} on ${when} and the no-show stands, so ${business.name} keeps the deposit. ${decision.note}`,
            business: `${booking.reference} on ${when}: the no-show stands and you keep the deposit. ${decision.note}`,
          };
      const title = 'No-show dispute decided';
      await notify(
        tx,
        {
          userId: booking.customerId,
          type: 'DISPUTE_DECIDED',
          title,
          body: outcome.customer,
          bookingId: booking.id,
        },
        now,
      );
      await notify(
        tx,
        {
          userId: business.ownerId,
          type: 'DISPUTE_DECIDED',
          title,
          body: outcome.business,
          bookingId: booking.id,
        },
        now,
      );
      await recordAudit(
        tx,
        {
          adminId: admin.id,
          action: 'DISPUTE_DECIDED',
          entityType: 'DISPUTE',
          entityId: id,
          details: { bookingId: booking.id, refund: decision.refund, refundSantim: refunded },
        },
        now,
      );
    });
    const [view] = await this.listDisputes('OPEN', [id]);
    if (!view) throw disputeNotFound();
    return view;
  }

  /**
   * What BOTA owes each business for deposits it holds (paid without a Chapa split): kept
   * deposits less BOTA's share and the company's fee, less what was already sent. A deposit is
   * kept once the visit is done, the customer cancelled late, or a no-show's dispute day passed
   * with no dispute (or the dispute went the business's way). Until then it is on hold.
   */
  async owed(exec: Executor = this.deps.db) {
    const now = this.now();
    const disputeOpenUntil = sql`${now.toISOString()}::timestamptz - make_interval(hours => ${DISPUTE_HOURS})`;
    const net = sql<number>`${payments.amountSantim} - ${payments.platformFeeSantim} - ${payments.gatewayFeeSantim}`;
    // coalesce: with no dispute row, a comparison on it is null, and `not null` matches nothing.
    const kept = sql`coalesce(
      ${bookings.status} = 'COMPLETED'
      or (${bookings.status} = 'CANCELLED' and ${bookings.cancelledBy} = 'CUSTOMER')
      or (${bookings.status} = 'NO_SHOW' and (
        ${noShowDisputes.status} = 'REJECTED'
        or (${noShowDisputes.id} is null and ${bookings.noShowAt} <= ${disputeOpenUntil})
      )),
      false
    )`;
    const held = await exec
      .select({
        businessId: businesses.id,
        businessName: businesses.name,
        bankName: businesses.payoutBankName,
        accountName: businesses.payoutAccountName,
        accountNumber: businesses.payoutAccountNumber,
        earned: sql<string>`coalesce(sum(${net}) filter (where ${kept}), 0)`,
        onHold: sql<string>`coalesce(sum(${net}) filter (where not ${kept}), 0)`,
      })
      .from(payments)
      .innerJoin(bookings, eq(bookings.id, payments.bookingId))
      .innerJoin(businesses, eq(businesses.id, bookings.businessId))
      .leftJoin(refunds, eq(refunds.paymentId, payments.id))
      .leftJoin(noShowDisputes, eq(noShowDisputes.bookingId, bookings.id))
      .where(
        and(
          eq(payments.status, 'SUCCEEDED'),
          eq(payments.splitSantim, 0),
          sql`${refunds.id} is null`,
        ),
      )
      .groupBy(businesses.id);
    const sent = await exec
      .select({
        businessId: businessPayouts.businessId,
        total: sql<string>`sum(${businessPayouts.amountSantim})`,
      })
      .from(businessPayouts)
      .groupBy(businessPayouts.businessId);
    const sentBy = new Map(sent.map((s) => [s.businessId, Number(s.total)]));
    const list = held.map((h) => {
      const earned = Number(h.earned);
      const paidOut = sentBy.get(h.businessId) ?? 0;
      return {
        businessId: h.businessId,
        businessName: h.businessName,
        earnedETB: santimToEtb(earned),
        paidOutETB: santimToEtb(paidOut),
        owedETB: santimToEtb(earned - paidOut),
        onHoldETB: santimToEtb(Number(h.onHold)),
        payoutAccount:
          h.bankName && h.accountName && h.accountNumber
            ? { bankName: h.bankName, accountName: h.accountName, accountNumber: h.accountNumber }
            : null,
      };
    });
    list.sort((a, b) => b.owedETB - a.owedETB || a.businessName.localeCompare(b.businessName));
    return { businesses: list };
  }

  /** Records money sent to a business by hand. Never more than BOTA owes it. */
  async recordPayout(
    admin: User,
    body: { businessId: string; amountETB: number; reference: string; note?: string | undefined },
  ) {
    if (!isUuid(body.businessId)) throw notFound('Business not found');
    const now = this.now();
    const amountSantim = etbToSantim(body.amountETB);
    return this.deps.db.transaction(async (tx) => {
      // One payout at a time per business, so two admins can't both send what is owed.
      const [business] = await tx
        .select()
        .from(businesses)
        .where(eq(businesses.id, body.businessId))
        .for('update');
      if (!business) throw notFound('Business not found');
      const owedNow = (await this.owed(tx)).businesses.find((b) => b.businessId === business.id);
      if (!owedNow || etbToSantim(owedNow.owedETB) < amountSantim) {
        throw badRequest('PAYOUT_TOO_MUCH', 'That is more than BOTA owes this business.', {
          owedETB: owedNow?.owedETB ?? 0,
        });
      }
      const [row] = await tx
        .insert(businessPayouts)
        .values({
          businessId: business.id,
          amountSantim,
          reference: body.reference,
          note: body.note ?? null,
          adminId: admin.id,
          createdAt: now,
        })
        .returning();
      if (!row) throw new Error('payout not recorded');
      await notify(
        tx,
        {
          userId: business.ownerId,
          type: 'PAYOUT_SENT',
          title: 'Deposits sent to you',
          body: `BOTA sent you ${etbText(amountSantim)} for deposits it held. Reference: ${body.reference}.`,
          bookingId: null,
        },
        now,
      );
      await recordAudit(
        tx,
        {
          adminId: admin.id,
          action: 'PAYOUT_RECORDED',
          entityType: 'BUSINESS',
          entityId: business.id,
          details: { payoutId: row.id, amountSantim },
        },
        now,
      );
      return {
        id: row.id,
        businessId: row.businessId,
        amountETB: santimToEtb(row.amountSantim),
        reference: row.reference,
        createdAt: row.createdAt.toISOString(),
      };
    });
  }
}
