import type {
  Checkout,
  CheckoutInput,
  PaymentGateway,
  RefundInput,
  RefundResult,
  VerifyResult,
} from './gateway.js';

type Outcome = 'PENDING' | 'SUCCEEDED' | 'FAILED';

/**
 * A pretend payment company for development and tests (decision 26). Its checkout page is served
 * by this server (`/payments/mock/:reference`) with a Pay and a Fail button. Remembers payments in
 * memory only. Never used in production: the config refuses it.
 */
export class MockGateway implements PaymentGateway {
  readonly name = 'MOCK' as const;
  readonly settlement = 'PLATFORM' as const;
  /** What the pretend company charges: 3%, like a card payment. */
  static readonly FEE_PERCENT = 3;

  private readonly payments = new Map<string, { amountSantim: number; outcome: Outcome }>();
  readonly refunds: RefundInput[] = [];
  /** Tests: make the next refunds fail with this. */
  failRefunds: Error | null = null;

  constructor(private readonly publicBaseUrl: string) {}

  createCheckout(input: CheckoutInput): Promise<Checkout> {
    if (!this.payments.has(input.merchantReference)) {
      this.payments.set(input.merchantReference, {
        amountSantim: input.amountSantim,
        outcome: 'PENDING',
      });
    }
    return Promise.resolve({
      checkoutUrl: `${this.publicBaseUrl}/payments/mock/${input.merchantReference}`,
      gatewayReference: `MOCK-${input.merchantReference}`,
      expiresAt: null,
    });
  }

  verify(payment: { merchantReference: string }): Promise<VerifyResult> {
    const p = this.payments.get(payment.merchantReference);
    if (!p || p.outcome === 'PENDING') return Promise.resolve({ status: 'PENDING' });
    if (p.outcome === 'FAILED') return Promise.resolve({ status: 'FAILED' });
    return Promise.resolve({
      status: 'SUCCEEDED',
      amountSantim: p.amountSantim,
      feeSantim: Math.round((p.amountSantim * MockGateway.FEE_PERCENT) / 100),
      gatewayReference: `MOCK-${payment.merchantReference}`,
    });
  }

  refund(input: RefundInput): Promise<RefundResult> {
    if (this.failRefunds) return Promise.reject(this.failRefunds);
    this.refunds.push(input);
    return Promise.resolve({
      status: 'SUCCEEDED',
      gatewayReference: `MOCK-${input.refundReference}`,
    });
  }

  /** The checkout page's buttons. False when there is no such checkout. */
  settle(merchantReference: string, outcome: 'SUCCEEDED' | 'FAILED'): boolean {
    const p = this.payments.get(merchantReference);
    if (!p) return false;
    if (p.outcome === 'PENDING') p.outcome = outcome;
    return true;
  }

  amountOf(merchantReference: string): number | undefined {
    return this.payments.get(merchantReference)?.amountSantim;
  }
}
