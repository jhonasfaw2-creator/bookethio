import { randomInt } from 'node:crypto';
import { and, desc, eq, or } from 'drizzle-orm';
import { z } from 'zod';
import type { AppDeps } from '../../app.js';
import type { Executor } from '../../db/client.js';
import { businesses, gifts, users, type Business, type Gift, type User } from '../../db/schema.js';
import { formatAddisDateTime } from '../../lib/clock-time.js';
import { AppError, conflict } from '../../lib/errors.js';
import { etbToSantim, santimToEtb } from '../../lib/money.js';
import { normalizeEthiopianPhone } from '../../lib/phone.js';
import type { SmsSender } from '../../lib/sms.js';
import { isUuid } from '../../lib/uuid.js';
import { notify } from '../notifications/service.js';

/**
 * Gifts: money to spend at one business, bought in the app. Paid through Chapa like a deposit:
 * the business's 90% goes straight to its payout account (so gifts need one), BOTA keeps 10%.
 * The recipient gets a text with the code and shows it at the business, which takes the amount
 * off the bill. A gift lasts a year and is not refunded.
 */

export const GIFT_DAYS = 365;
const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

export function newGiftCode(): string {
  let code = '';
  for (let i = 0; i < 8; i++) code += CODE_ALPHABET.charAt(randomInt(CODE_ALPHABET.length));
  return code;
}

export const buyGiftBody = z.object({
  businessId: z.string(),
  amountETB: z.number().int().min(100).max(20_000),
  recipientName: z.string().trim().min(2).max(60),
  recipientPhone: z.string().trim().max(20),
  message: z
    .string()
    .trim()
    .max(140)
    .optional()
    .transform((v) => (v === '' ? undefined : v)),
  method: z.enum(['chapa', 'telebirr', 'mock']).default('chapa'),
});
export type BuyGiftBody = z.infer<typeof buyGiftBody>;

export const giftView = z.object({
  id: z.string(),
  businessId: z.string(),
  businessName: z.string(),
  amountETB: z.number(),
  balanceETB: z.number(),
  status: z.enum(['AWAITING_PAYMENT', 'ACTIVE', 'USED', 'EXPIRED']),
  recipientName: z.string(),
  message: z.string().nullable(),
  /** Shown to the buyer and the recipient once paid. */
  code: z.string().nullable(),
  expiresAt: z.string().nullable(),
  /** "sent" or "received", from the reader's side. */
  direction: z.enum(['sent', 'received']),
});
export type GiftView = z.infer<typeof giftView>;

export const businessGiftView = z.object({
  code: z.string(),
  recipientName: z.string(),
  amountETB: z.number(),
  balanceETB: z.number(),
  status: z.enum(['AWAITING_PAYMENT', 'ACTIVE', 'USED', 'EXPIRED']),
  expiresAt: z.string().nullable(),
});
export const redeemBody = z.object({ amountETB: z.number().positive().max(20_000) });
export const codeParams = z.object({ code: z.string().trim().min(4).max(20) });

const notFound = () => new AppError(404, 'GIFT_NOT_FOUND', 'No gift with that code here');

/** The gift as stored, read for an owner, with expiry applied. */
function statusOf(g: Gift, now: Date): Gift['status'] {
  if (g.status === 'ACTIVE' && g.expiresAt && g.expiresAt <= now) return 'EXPIRED';
  return g.status;
}

/** Called when a gift's payment succeeds: it becomes spendable and the recipient is told. */
export async function activateGift(
  tx: Executor,
  giftId: string,
  now: Date,
  sms: SmsSender,
  log?: { error: (o: object, msg: string) => void },
): Promise<void> {
  const expiresAt = new Date(now.getTime() + GIFT_DAYS * 86_400_000);
  const [gift] = await tx
    .update(gifts)
    .set({ status: 'ACTIVE', paidAt: now, expiresAt })
    .where(and(eq(gifts.id, giftId), eq(gifts.status, 'AWAITING_PAYMENT')))
    .returning();
  if (!gift) return;
  const [row] = await tx
    .select({ business: businesses, buyer: users })
    .from(businesses)
    .innerJoin(users, eq(users.id, gift.buyerId))
    .where(eq(businesses.id, gift.businessId));
  if (!row) return;
  const amount = `ETB ${santimToEtb(gift.amountSantim).toLocaleString('en-US')}`;
  await notify(
    tx,
    {
      userId: gift.buyerId,
      type: 'GIFT_SENT',
      title: 'Your gift is on its way',
      body: `${gift.recipientName} gets a text with the ${amount} gift for ${row.business.name}.`,
      bookingId: null,
    },
    now,
  );
  const [recipient] = await tx.select().from(users).where(eq(users.phone, gift.recipientPhone));
  if (recipient) {
    await notify(
      tx,
      {
        userId: recipient.id,
        type: 'GIFT_RECEIVED',
        title: `A gift from ${row.buyer.name ?? 'a friend'}`,
        body: `${amount} to spend at ${row.business.name}. Code ${gift.code}.`,
        bookingId: null,
      },
      now,
    );
  }
  // The text goes out on its own: a failed SMS must not undo the payment.
  const from = row.buyer.name ?? 'A friend';
  const text =
    `${from} sent you a ${amount} gift at ${row.business.name} on BOTA. ` +
    `Show code ${gift.code} there before ${formatAddisDateTime(expiresAt).split(',')[0] ?? ''}.` +
    (gift.message ? ` "${gift.message}"` : '');
  sms.sendText(gift.recipientPhone, text).catch((err: unknown) => {
    log?.error({ err, gift: gift.id }, 'gift text failed');
  });
}

export class GiftService {
  constructor(private readonly deps: AppDeps) {}

  private now(): Date {
    return this.deps.now?.() ?? new Date();
  }

  /** Makes the gift, waiting for payment; the caller starts the checkout. */
  async create(buyer: User, body: BuyGiftBody): Promise<{ gift: Gift; business: Business }> {
    if (!isUuid(body.businessId)) throw new AppError(404, 'NOT_FOUND', 'Provider not found');
    const phone = normalizeEthiopianPhone(body.recipientPhone);
    if (!phone) throw conflict('BAD_PHONE', 'Enter an Ethiopian mobile number for them.');
    const [business] = await this.deps.db
      .select()
      .from(businesses)
      .where(eq(businesses.id, body.businessId));
    if (!business) throw new AppError(404, 'NOT_FOUND', 'Provider not found');
    if (business.ownerId === buyer.id) {
      throw conflict('OWN_BUSINESS', "You can't buy a gift for your own business.");
    }
    // The business's share must go straight to it (no money held by BOTA for gifts).
    if (!business.chapaSubaccountRef) {
      throw conflict('GIFTS_UNAVAILABLE', `${business.name} doesn't take gifts yet.`);
    }
    for (let attempt = 0; attempt < 5; attempt++) {
      const inserted = await this.deps.db
        .insert(gifts)
        .values({
          code: newGiftCode(),
          businessId: business.id,
          buyerId: buyer.id,
          recipientName: body.recipientName,
          recipientPhone: phone,
          message: body.message ?? null,
          amountSantim: etbToSantim(body.amountETB),
          balanceSantim: etbToSantim(body.amountETB),
          createdAt: this.now(),
        })
        .onConflictDoNothing({ target: gifts.code })
        .returning();
      if (inserted[0]) return { gift: inserted[0], business };
    }
    throw new Error('could not make a unique gift code');
  }

  /** Gifts I bought and gifts sent to my number. */
  async mine(user: User): Promise<GiftView[]> {
    const now = this.now();
    const rows = await this.deps.db
      .select({ gift: gifts, businessName: businesses.name })
      .from(gifts)
      .innerJoin(businesses, eq(businesses.id, gifts.businessId))
      .where(or(eq(gifts.buyerId, user.id), eq(gifts.recipientPhone, user.phone)))
      .orderBy(desc(gifts.createdAt))
      .limit(100);
    return rows
      .filter((r) => r.gift.buyerId === user.id || r.gift.status !== 'AWAITING_PAYMENT')
      .map(({ gift: g, businessName }) => ({
        id: g.id,
        businessId: g.businessId,
        businessName,
        amountETB: santimToEtb(g.amountSantim),
        balanceETB: santimToEtb(g.balanceSantim),
        status: statusOf(g, now),
        recipientName: g.recipientName,
        message: g.message,
        code: g.status === 'AWAITING_PAYMENT' ? null : g.code,
        expiresAt: g.expiresAt?.toISOString() ?? null,
        direction: g.buyerId === user.id ? ('sent' as const) : ('received' as const),
      }));
  }

  private async byCode(business: Business, code: string): Promise<Gift> {
    const [gift] = await this.deps.db
      .select()
      .from(gifts)
      .where(and(eq(gifts.businessId, business.id), eq(gifts.code, code.toUpperCase())));
    if (!gift || gift.status === 'AWAITING_PAYMENT') throw notFound();
    return gift;
  }

  private view(g: Gift) {
    return {
      code: g.code,
      recipientName: g.recipientName,
      amountETB: santimToEtb(g.amountSantim),
      balanceETB: santimToEtb(g.balanceSantim),
      status: statusOf(g, this.now()),
      expiresAt: g.expiresAt?.toISOString() ?? null,
    };
  }

  async lookup(business: Business, code: string) {
    return this.view(await this.byCode(business, code));
  }

  /** The business takes [amountETB] off the gift at the till. */
  async redeem(business: Business, code: string, amountETB: number) {
    const gift = await this.byCode(business, code);
    const status = statusOf(gift, this.now());
    if (status !== 'ACTIVE') {
      throw conflict(
        'GIFT_NOT_ACTIVE',
        status === 'USED' ? 'This gift is used up.' : 'This gift has expired.',
      );
    }
    const take = etbToSantim(amountETB);
    if (take > gift.balanceSantim) {
      throw conflict(
        'GIFT_TOO_LITTLE',
        `Only ETB ${String(santimToEtb(gift.balanceSantim))} is left on this gift.`,
      );
    }
    const balance = gift.balanceSantim - take;
    const [after] = await this.deps.db
      .update(gifts)
      .set({ balanceSantim: balance, status: balance === 0 ? 'USED' : 'ACTIVE' })
      .where(and(eq(gifts.id, gift.id), eq(gifts.balanceSantim, gift.balanceSantim)))
      .returning();
    if (!after) throw conflict('GIFT_CHANGED', 'This gift just changed. Try again.');
    return this.view(after);
  }

  async get(giftId: string, buyer: User): Promise<Gift> {
    if (!isUuid(giftId)) throw notFound();
    const [gift] = await this.deps.db
      .select()
      .from(gifts)
      .where(and(eq(gifts.id, giftId), eq(gifts.buyerId, buyer.id)));
    if (!gift) throw notFound();
    return gift;
  }
}
