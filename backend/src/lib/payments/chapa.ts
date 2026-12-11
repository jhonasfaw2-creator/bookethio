import { createHmac, timingSafeEqual } from 'node:crypto';
import { z } from 'zod';
import {
  type Checkout,
  type CheckoutInput,
  GatewayError,
  type PaymentGateway,
  type RefundInput,
  type RefundResult,
  type VerifyResult,
} from './gateway.js';

/**
 * Chapa, API v2 (decision 27). Official docs: https://docs.chapa.global (v2 pages).
 * Every amount Chapa sends or takes is in cents (santim), like ours.
 */
export const CHAPA_BASE_URL = 'https://api.chapa.global';
const TIMEOUT_MS = 15_000;

type Fetch = typeof fetch;

export interface ChapaOptions {
  secretKey: string;
  /** Tests point this at a fake. */
  fetch?: Fetch;
  baseUrl?: string;
}

export interface ChapaBank {
  slug: string;
  name: string;
  type: string;
}

export interface SubaccountInput {
  businessName: string;
  bankSlug: string;
  bankName: string;
  accountNumber: string;
  accountName: string;
  /** Chapa's default share for the business, used only when a payment names none. */
  defaultPercent: number;
}

const envelope = z.object({
  status: z.string(),
  message: z.unknown().optional(),
  data: z.unknown().optional(),
  error: z.object({ code: z.string().optional() }).nullish(),
});

const cents = z.union([z.number(), z.string()]).transform((v) => Math.round(Number(v)));

const hostedData = z.object({
  checkout_url: z.url(),
  expires_at: z.string().nullish(),
});

const verifyData = z.object({
  chapa_reference: z.string().nullish(),
  merchant_reference: z.string().nullish(),
  amount: cents,
  currency: z.string().nullish(),
  status: z.string(),
  service_fee: cents.nullish(),
});

const refundData = z.object({
  chapa_reference: z.string(),
  status: z.string(),
});

const bankItem = z.object({
  bank_slug: z.string(),
  bank_name: z.string(),
  type: z.string().nullish(),
  is_active: z.boolean().nullish(),
});

const subaccountData = z.object({ subaccount_reference: z.string() });

/** Chapa's payment statuses (verify page). Unknown ones wait, so nothing is lost by guessing. */
function paymentStatusOf(status: string): 'SUCCEEDED' | 'PENDING' | 'FAILED' {
  switch (status.toUpperCase()) {
    case 'SUCCESS':
    // Refunded later (seen in test mode after a refund): it was paid.
    case 'PARTIALLY_REFUNDED':
    case 'FULLY_REFUNDED':
    case 'REFUNDED':
      return 'SUCCEEDED';
    case 'FAILED':
    case 'CANCELLED':
    case 'BLOCKED':
      return 'FAILED';
    default:
      // PENDING, INCOMPLETE, AUTH_NEEDED: the customer may still finish.
      return 'PENDING';
  }
}

function refundStatusOf(status: string): RefundResult['status'] {
  const s = status.toUpperCase();
  if (s === 'SUCCESS') return 'SUCCEEDED';
  if (s === 'FAILED') return 'FAILED';
  return 'PENDING';
}

/** "Abebe Kebede Tesfaye" → first "Abebe", last "Kebede Tesfaye". */
function splitName(name: string | null): { first_name: string; last_name?: string } | null {
  const parts = (name ?? '').trim().split(/\s+/).filter(Boolean);
  const [first, ...rest] = parts;
  if (!first) return null;
  return rest.length > 0 ? { first_name: first, last_name: rest.join(' ') } : { first_name: first };
}

/** Plain words only: payment pages are picky about symbols. */
const plain = (s: string, max: number) =>
  s
    .replace(/[^\p{L}\p{N} .,-]/gu, ' ')
    .replace(/\s+/g, ' ')
    .trim()
    .slice(0, max);

/** Chapa's own reference: the last part of the checkout address (accept-payment page). */
export function chapaReferenceOf(checkoutUrl: string): string | null {
  try {
    const last = new URL(checkoutUrl).pathname.split('/').filter(Boolean).pop();
    return last ?? null;
  } catch {
    return null;
  }
}

export class ChapaGateway implements PaymentGateway {
  readonly name = 'CHAPA' as const;
  readonly settlement = 'SPLIT' as const;
  readonly mode: 'test' | 'live';
  private readonly fetch: Fetch;
  private readonly baseUrl: string;
  private banks: { at: number; list: ChapaBank[] } | null = null;

  constructor(private readonly options: ChapaOptions) {
    this.fetch = options.fetch ?? fetch;
    this.baseUrl = options.baseUrl ?? CHAPA_BASE_URL;
    this.mode = options.secretKey.startsWith('CHAPA_LIVE_') ? 'live' : 'test';
  }

  /**
   * One call to Chapa. Network trouble, timeouts, 408, 429 and 5xx may be tried again;
   * other errors are final. Returns `data`, or null on 404 when `notFoundIsNull`.
   */
  private async call(
    method: 'GET' | 'POST',
    path: string,
    init: { body?: unknown; idempotencyKey?: string; notFoundIsNull?: boolean } = {},
  ): Promise<unknown> {
    const headers: Record<string, string> = {
      Authorization: `Bearer ${this.options.secretKey}`,
      Accept: 'application/json',
    };
    if (init.body !== undefined) headers['Content-Type'] = 'application/json';
    if (init.idempotencyKey) headers['Idempotency-Key'] = init.idempotencyKey;

    let res: Response;
    try {
      res = await this.fetch(`${this.baseUrl}${path}`, {
        method,
        headers,
        ...(init.body === undefined ? {} : { body: JSON.stringify(init.body) }),
        signal: AbortSignal.timeout(TIMEOUT_MS),
      });
    } catch (err) {
      throw new GatewayError(
        `chapa ${method} ${path}: ${err instanceof Error ? err.message : String(err)}`,
        true,
      );
    }
    if (res.status === 404 && init.notFoundIsNull) return null;

    const text = await res.text();
    let parsed: z.infer<typeof envelope> | null = null;
    try {
      const json: unknown = JSON.parse(text);
      const r = envelope.safeParse(json);
      if (r.success) parsed = r.data;
    } catch {
      // Not JSON: a proxy page or an outage.
    }
    if (!res.ok || parsed?.status !== 'success') {
      const code = parsed?.error?.code ?? 'UNKNOWN';
      const message = typeof parsed?.message === 'string' ? parsed.message : text.slice(0, 200);
      const retryable = res.status >= 500 || res.status === 408 || res.status === 429 || !parsed;
      throw new GatewayError(
        `chapa ${method} ${path} → ${String(res.status)} ${code}: ${message}`,
        retryable,
      );
    }
    return parsed.data;
  }

  private parse<T>(schema: z.ZodType<T>, data: unknown, what: string): T {
    const r = schema.safeParse(data);
    if (!r.success) throw new GatewayError(`chapa ${what}: unexpected answer`, false);
    return r.data;
  }

  async createCheckout(input: CheckoutInput): Promise<Checkout> {
    const customer = splitName(input.customer.name);
    const body = {
      amount: input.amountSantim,
      currency: 'ETB',
      merchant_reference: input.merchantReference,
      ...(customer ? { customer } : {}),
      callback_url: input.callbackUrl,
      return_url: input.returnUrl,
      customization: {
        title: plain(input.title, 50),
        description: plain(input.description, 100),
      },
      // Chapa split: split_value is what the business receives; flat is in cents.
      ...(input.split
        ? {
            subaccounts: [
              {
                subaccount_reference: input.split.subaccountReference,
                split_type: 'flat',
                split_value: input.split.amountSantim,
              },
            ],
          }
        : {}),
      meta: { merchant_reference: input.merchantReference },
    };
    const data = this.parse(
      hostedData,
      await this.call('POST', '/v2/payments/hosted', {
        body,
        idempotencyKey: input.idempotencyKey,
      }),
      'checkout',
    );
    return {
      checkoutUrl: data.checkout_url,
      gatewayReference: chapaReferenceOf(data.checkout_url),
      expiresAt: data.expires_at ? new Date(data.expires_at) : null,
    };
  }

  async verify(payment: {
    merchantReference: string;
    gatewayReference: string | null;
  }): Promise<VerifyResult> {
    // Verify takes Chapa's reference or ours; ours is always known.
    const raw = await this.call(
      'GET',
      `/v2/payments/${encodeURIComponent(payment.merchantReference)}/verify`,
      { notFoundIsNull: true },
    );
    if (raw === null) return { status: 'PENDING' };
    const data = this.parse(verifyData, raw, 'verify');
    if (data.merchant_reference && data.merchant_reference !== payment.merchantReference) {
      throw new GatewayError('chapa verify: answer is about another payment', false);
    }
    const status = paymentStatusOf(data.status);
    if (status !== 'SUCCEEDED') return { status };
    if (data.currency && data.currency.toUpperCase() !== 'ETB') {
      throw new GatewayError(`chapa verify: paid in ${data.currency}`, false);
    }
    return {
      status: 'SUCCEEDED',
      amountSantim: data.amount,
      feeSantim: data.service_fee ?? 0,
      gatewayReference: data.chapa_reference ?? payment.gatewayReference,
    };
  }

  async refund(input: RefundInput): Promise<RefundResult> {
    const data = this.parse(
      refundData,
      await this.call('POST', '/v2/refunds', {
        idempotencyKey: input.idempotencyKey,
        body: {
          payment_reference: input.payment.gatewayReference ?? input.payment.merchantReference,
          amount: input.amountSantim,
          reason: input.reason.slice(0, 400),
          merchant_reference: input.refundReference,
        },
      }),
      'refund',
    );
    return { status: refundStatusOf(data.status), gatewayReference: data.chapa_reference };
  }

  async verifyRefund(gatewayReference: string): Promise<RefundResult> {
    const data = this.parse(
      refundData,
      await this.call('GET', `/v2/refunds/${encodeURIComponent(gatewayReference)}/verify`),
      'refund verify',
    );
    return { status: refundStatusOf(data.status), gatewayReference: data.chapa_reference };
  }

  /** Banks and wallets Chapa pays out to in Ethiopia, kept for an hour. */
  async listBanks(now = Date.now()): Promise<ChapaBank[]> {
    if (this.banks && now - this.banks.at < 3_600_000) return this.banks.list;
    const data = this.parse(
      z.array(bankItem),
      await this.call('GET', '/v2/payouts/banks?country=ET'),
      'banks',
    );
    const list = data
      .filter((b) => b.is_active !== false)
      .map((b) => ({ slug: b.bank_slug, name: b.bank_name, type: b.type ?? 'bank' }))
      .sort((a, b) => a.name.localeCompare(b.name));
    this.banks = { at: now, list };
    return list;
  }

  /** Registers a business's bank account with Chapa; returns Chapa's reference for it. */
  async createSubaccount(input: SubaccountInput): Promise<string> {
    const data = this.parse(
      subaccountData,
      await this.call('POST', '/v2/subaccounts', {
        body: {
          subaccount_name: plain(input.businessName, 100) || 'Business',
          account: {
            account_number: input.accountNumber,
            account_name: input.accountName,
            bank_slug: input.bankSlug,
            bank_name: input.bankName,
          },
          currency: 'ETB',
          split_type: 'percentage',
          split_value: input.defaultPercent,
        },
      }),
      'subaccount',
    );
    return data.subaccount_reference;
  }
}

/**
 * Checks Chapa's webhook signature: `x-chapa-signature` is the lowercase hex HMAC-SHA256 of the
 * raw body with the webhook secret (docs: integrations/webhooks). Constant-time compare.
 */
export function chapaSignatureValid(
  rawBody: Buffer,
  header: string | string[] | undefined,
  secret: string,
): boolean {
  const given = Array.isArray(header) ? header[0] : header;
  if (!given || !/^[0-9a-f]{64}$/i.test(given)) return false;
  const expected = createHmac('sha256', secret).update(rawBody).digest();
  return timingSafeEqual(expected, Buffer.from(given.toLowerCase(), 'hex'));
}

/** The webhook fields we use; the rest is ignored because every event is verified with Chapa. */
export const chapaWebhook = z.object({
  webhook_type: z.string().optional(),
  event: z.string().optional(),
  mode: z.string().optional(),
  merchant_reference: z.string().nullish(),
  chapa_reference: z.string().nullish(),
});
export type ChapaWebhook = z.infer<typeof chapaWebhook>;
