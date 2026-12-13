import type { FastifyInstance } from 'fastify';
import type { ZodTypeProvider } from 'fastify-type-provider-zod';
import { eq } from 'drizzle-orm';
import { z } from 'zod';
import type { AppDeps } from '../../app.js';
import { type Business, businesses, type User } from '../../db/schema.js';
import { authOf, requireAuth } from '../../lib/auth/guard.js';
import { ChapaGateway } from '../../lib/payments/chapa.js';
import { GatewayError } from '../../lib/payments/gateway.js';
import { AppError, badRequest, notFound } from '../../lib/errors.js';
import { BusinessService } from '../providers/business.service.js';

/**
 * Where a business is paid its share of deposits (decision 27). With Chapa the account is
 * registered as a Chapa "subaccount", and every payment splits straight into it.
 */
export const payoutBody = z.object({
  bankSlug: z.string().min(1).max(60),
  accountNumber: z
    .string()
    .transform((s) => s.replace(/[\s-]/g, ''))
    .pipe(z.string().regex(/^\d{6,24}$/, 'digits only')),
  accountName: z.string().trim().min(2).max(100),
});
export type PayoutBody = z.infer<typeof payoutBody>;

export const payoutResponse = z.object({
  /** False until a payment company that pays businesses directly is set up on the server. */
  available: z.boolean(),
  /** The business's share goes straight to this account. */
  ready: z.boolean(),
  account: z
    .object({
      bankSlug: z.string(),
      bankName: z.string(),
      accountName: z.string(),
      /** Only the end of the number is shown back. */
      accountNumberEnd: z.string(),
    })
    .nullable(),
});
export type PayoutResponse = z.infer<typeof payoutResponse>;

const banksResponse = z.object({
  banks: z.array(z.object({ slug: z.string(), name: z.string(), type: z.string() })),
});

const payoutUnavailable = () =>
  new AppError(502, 'PAYMENT_UNAVAILABLE', "Payouts can't be set up right now. Please try again.");

function toPayout(b: Business, available: boolean): PayoutResponse {
  const account =
    b.payoutBankSlug && b.payoutAccountNumber && b.payoutAccountName
      ? {
          bankSlug: b.payoutBankSlug,
          bankName: b.payoutBankName ?? b.payoutBankSlug,
          accountName: b.payoutAccountName,
          accountNumberEnd: b.payoutAccountNumber.slice(-4),
        }
      : null;
  return { available, ready: available && Boolean(b.chapaSubaccountRef), account };
}

export class PayoutService {
  private readonly business: BusinessService;

  constructor(private readonly deps: AppDeps) {
    this.business = new BusinessService(deps);
  }

  private chapa(): ChapaGateway | null {
    const g = this.deps.payments?.get('CHAPA');
    return g instanceof ChapaGateway ? g : null;
  }

  async banks() {
    const chapa = this.chapa();
    if (!chapa) return { banks: [] };
    try {
      return { banks: await chapa.listBanks() };
    } catch (err) {
      if (err instanceof GatewayError) throw payoutUnavailable();
      throw err;
    }
  }

  async viewMine(owner: User): Promise<PayoutResponse> {
    return toPayout(await this.business.getMine(owner), this.chapa() !== null);
  }

  /** Saves the account and registers it with Chapa. Saving the same account again changes nothing. */
  async setMine(owner: User, body: PayoutBody): Promise<PayoutResponse> {
    const chapa = this.chapa();
    if (!chapa) throw notFound('Payouts are not available yet.');
    const business = await this.business.getMine(owner);
    const same =
      business.chapaSubaccountRef &&
      business.payoutBankSlug === body.bankSlug &&
      business.payoutAccountNumber === body.accountNumber &&
      business.payoutAccountName === body.accountName;
    if (same) return toPayout(business, true);

    const { banks } = await this.banks();
    const bank = banks.find((b) => b.slug === body.bankSlug);
    if (!bank) throw badRequest('UNKNOWN_BANK', 'Pick a bank or wallet from the list.');

    let reference: string;
    try {
      reference = await chapa.createSubaccount({
        businessName: business.name,
        bankSlug: bank.slug,
        bankName: bank.name,
        accountNumber: body.accountNumber,
        accountName: body.accountName,
        defaultPercent: 100 - this.deps.config.payments.platformFeePercent,
      });
    } catch (err) {
      if (err instanceof GatewayError) {
        if (err.retryable) throw payoutUnavailable();
        throw badRequest('PAYOUT_ACCOUNT_REJECTED', rejectionText(err.message, bank.name));
      }
      throw err;
    }

    const [saved] = await this.deps.db
      .update(businesses)
      .set({
        payoutBankSlug: bank.slug,
        payoutBankName: bank.name,
        payoutAccountNumber: body.accountNumber,
        payoutAccountName: body.accountName,
        chapaSubaccountRef: reference,
        updatedAt: new Date(),
      })
      .where(eq(businesses.id, business.id))
      .returning();
    if (!saved) throw notFound();
    return toPayout(saved, true);
  }
}

export function payoutRoutes(app: FastifyInstance, deps: AppDeps): void {
  const payouts = new PayoutService(deps);
  const onRequest = requireAuth(deps, { roles: ['PROVIDER'] });
  const r = app.withTypeProvider<ZodTypeProvider>();
  const tags = ['provider'];

  r.get('/payments/banks', { schema: { tags, response: { 200: banksResponse } } }, () =>
    payouts.banks(),
  );

  r.get(
    '/providers/me/payout',
    { onRequest, schema: { tags, response: { 200: payoutResponse } } },
    (request) => payouts.viewMine(authOf(request).user),
  );

  r.put(
    '/providers/me/payout',
    { onRequest, schema: { tags, body: payoutBody, response: { 200: payoutResponse } } },
    (request) => payouts.setMine(authOf(request).user, request.body),
  );
}

/**
 * Says why Chapa refused an account, in words a business owner can act on. Chapa's own reason is
 * the tail of the gateway error ("... → 400 INVALID_FORMAT: Invalid account number for the
 * selected bank"); it carries no secrets, only what was wrong with the account.
 */
export function rejectionText(gatewayMessage: string, bankName: string): string {
  const reason = gatewayMessage.split(': ').slice(1).join(': ').trim();
  if (/account number/i.test(reason)) {
    return `Chapa says this isn't a valid ${bankName} account number. Check the digits and try again.`;
  }
  if (/name/i.test(reason)) {
    return `Chapa says the name doesn't match this ${bankName} account. Use the name exactly as the bank has it.`;
  }
  return reason
    ? `Chapa didn't accept this account: ${reason.replace(/\.$/, '')}.`
    : 'Chapa did not accept this account. Check the number and name.';
}
