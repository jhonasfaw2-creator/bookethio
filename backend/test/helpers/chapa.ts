import { createHmac } from 'node:crypto';

/**
 * A stand-in for Chapa's API v2, shaped like the examples in https://docs.chapa.global (v2).
 * Pass `fake.fetch` to ChapaGateway. Everything it was asked is in `requests`.
 */
export interface FakeRequest {
  method: string;
  path: string;
  headers: Record<string, string>;
  body: Record<string, unknown> | null;
}

interface FakePayment {
  merchantReference: string;
  chapaReference: string;
  amount: number;
  status: string;
  idempotencyKey: string;
}

interface FakeRefund {
  chapaReference: string;
  paymentReference: string;
  amount: number;
  status: string;
  idempotencyKey: string;
}

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });
const ok = (message: string, data: unknown) => json(200, { status: 'success', message, data });
const error = (status: number, code: string, message: string) =>
  json(status, { status: 'error', message, error: { code, details: null } });

export class FakeChapa {
  readonly requests: FakeRequest[] = [];
  readonly payments = new Map<string, FakePayment>();
  readonly refunds = new Map<string, FakeRefund>();
  /** Answer the next calls with this instead (status, then body; or 'network' to throw). */
  readonly next: (Response | 'network')[] = [];
  /** The fee Chapa takes, in percent. */
  feePercent = 3;
  /** Chapa's default, seen in test mode: the customer pays the fee on top of the amount. */
  feeOnTop = true;
  refundStatus = 'PENDING';
  rejectAccounts = false;
  private counter = 0;

  readonly fetch = (input: string | URL | Request, init?: RequestInit): Promise<Response> => {
    const url = new URL(
      typeof input === 'string' ? input : input instanceof URL ? input : input.url,
    );
    const headers = Object.fromEntries(
      Object.entries((init?.headers ?? {}) as Record<string, string>).map(([k, v]) => [
        k.toLowerCase(),
        v,
      ]),
    );
    const body =
      typeof init?.body === 'string' ? (JSON.parse(init.body) as Record<string, unknown>) : null;
    const req: FakeRequest = {
      method: init?.method ?? 'GET',
      path: url.pathname + url.search,
      headers,
      body,
    };
    this.requests.push(req);
    const override = this.next.shift();
    if (override === 'network') return Promise.reject(new TypeError('fetch failed'));
    if (override) return Promise.resolve(override);
    if (!headers.authorization?.startsWith('Bearer CHAPA_')) {
      return Promise.resolve(error(401, 'UNAUTHORIZED', 'Invalid API key'));
    }
    return Promise.resolve(this.route(req, url));
  };

  private route(req: FakeRequest, url: URL): Response {
    const p = url.pathname;
    const b = req.body ?? {};
    if (req.method === 'POST' && p === '/v2/payments/hosted') {
      const key = req.headers['idempotency-key'];
      if (!key) return error(400, 'MISSING_REQUIRED_FIELD', 'Idempotency-Key header is required');
      const merchantReference = String(b.merchant_reference);
      const existing = this.payments.get(merchantReference);
      if (existing && existing.idempotencyKey !== key) {
        return error(409, 'INVALID_STATE', 'Merchant reference has been used before');
      }
      const payment = existing ?? {
        merchantReference,
        chapaReference: `CH${String(++this.counter).padStart(10, '0')}`,
        amount: Number(b.amount),
        status: 'PENDING',
        idempotencyKey: key,
      };
      this.payments.set(merchantReference, payment);
      return ok('Payment initiated successfully', {
        checkout_url: `https://checkout.chapa.global/${payment.chapaReference}`,
        created_at: '2026-12-08T09:00:00Z',
        expires_at: '2026-12-09T09:00:00Z',
      });
    }
    const verify = /^\/v2\/payments\/([^/]+)\/verify$/.exec(p);
    if (req.method === 'GET' && verify) {
      const ref = decodeURIComponent(verify[1] ?? '');
      const payment = [...this.payments.values()].find(
        (x) => x.merchantReference === ref || x.chapaReference === ref,
      );
      if (!payment) return error(404, 'NOT_FOUND', 'Payment not found');
      return ok('Payment details', {
        chapa_reference: payment.chapaReference,
        merchant_reference: payment.merchantReference,
        amount: payment.amount + (this.feeOnTop ? this.feeOf(payment.amount) : 0),
        currency: 'ETB',
        status: payment.status,
        payment_method: 'telebirr',
        service_fee: this.feeOf(payment.amount),
      });
    }
    if (req.method === 'POST' && p === '/v2/refunds') {
      const key = req.headers['idempotency-key'] ?? '';
      const existing = [...this.refunds.values()].find((r) => r.idempotencyKey === key);
      const refund = existing ?? {
        chapaReference: `REF${String(++this.counter).padStart(10, '0')}`,
        paymentReference: String(b.payment_reference),
        amount: Number(b.amount),
        status: this.refundStatus,
        idempotencyKey: key,
      };
      this.refunds.set(refund.chapaReference, refund);
      return ok('Refund created successfully', {
        chapa_reference: refund.chapaReference,
        payment_reference: refund.paymentReference,
        amount: refund.amount,
        currency: 'ETB',
        status: refund.status,
      });
    }
    const refundVerify = /^\/v2\/refunds\/([^/]+)\/verify$/.exec(p);
    if (req.method === 'GET' && refundVerify) {
      const refund = this.refunds.get(decodeURIComponent(refundVerify[1] ?? ''));
      if (!refund) return error(404, 'NOT_FOUND', 'Refund not found');
      return ok('Refund details', {
        chapa_reference: refund.chapaReference,
        payment_reference: refund.paymentReference,
        amount: refund.amount,
        currency: 'ETB',
        status: refund.status,
      });
    }
    if (req.method === 'GET' && p === '/v2/payouts/banks') {
      return ok('Banks retrieved', [
        { bank_name: 'Telebirr', bank_slug: 'telebirr', type: 'mobile_money', is_active: true },
        {
          bank_name: 'Commercial Bank of Ethiopia',
          bank_slug: 'cbe',
          type: 'bank',
          is_active: true,
        },
        { bank_name: 'Closed Bank', bank_slug: 'closed', type: 'bank', is_active: false },
      ]);
    }
    if (req.method === 'POST' && p === '/v2/subaccounts') {
      if (this.rejectAccounts)
        return error(400, 'INVALID_FORMAT', 'Invalid account number for the selected bank');
      return ok('Subaccount created successfully', {
        subaccount_reference: `SUB_${String(++this.counter)}`,
      });
    }
    return error(404, 'NOT_FOUND', 'No such route');
  }

  /** The customer finishes (or abandons) paying on Chapa's page. */
  set(merchantReference: string, status: string): void {
    const p = this.payments.get(merchantReference);
    if (!p) throw new Error(`no chapa payment ${merchantReference}`);
    p.status = status;
  }

  setRefund(chapaReference: string, status: string): void {
    const r = this.refunds.get(chapaReference);
    if (!r) throw new Error(`no chapa refund ${chapaReference}`);
    r.status = status;
  }

  private feeOf(amount: number): number {
    return Math.round((amount * this.feePercent) / 100);
  }

  last(path: string): FakeRequest | undefined {
    return this.requests.filter((r) => r.path.startsWith(path)).pop();
  }
}

/** Signs a webhook body the way Chapa does: hex HMAC-SHA256 of the raw body. */
export const chapaSign = (body: string, secret: string) =>
  createHmac('sha256', secret).update(body).digest('hex');
