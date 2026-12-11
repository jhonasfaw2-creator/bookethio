import type { PaymentGatewayName } from '../../db/schema.js';

/**
 * One payment company behind a small interface: start a checkout, ask how it went, refund
 * (decision 26). The booking rules never depend on which company took the money.
 */
export interface CheckoutInput {
  /** Ours: letters and digits, 20 at most. */
  merchantReference: string;
  amountSantim: number;
  /** Same key on a retry of the same checkout, so it is never created twice. */
  idempotencyKey: string;
  customer: { name: string | null; phone: string };
  title: string;
  description: string;
  /** Where the customer's browser goes after paying. */
  returnUrl: string;
  /** Where the company calls us (webhook). */
  callbackUrl: string;
  /** Chapa: the business's share, paid straight to its bank account. */
  split?: { subaccountReference: string; amountSantim: number };
}

export interface Checkout {
  checkoutUrl: string;
  /** The company's own reference, when it gives one up front. */
  gatewayReference: string | null;
  expiresAt: Date | null;
}

export type VerifyResult =
  | {
      status: 'SUCCEEDED';
      amountSantim: number;
      feeSantim: number;
      gatewayReference: string | null;
    }
  | { status: 'PENDING' }
  | { status: 'FAILED' };

export interface RefundInput {
  /** The refund row's id: one refund, however many retries. */
  idempotencyKey: string;
  /** Ours for the refund, letters and digits, 20 at most. */
  refundReference: string;
  payment: { merchantReference: string; gatewayReference: string | null };
  amountSantim: number;
  reason: string;
}

export interface RefundResult {
  status: 'SUCCEEDED' | 'PENDING' | 'FAILED';
  gatewayReference: string | null;
}

export interface PaymentGateway {
  readonly name: PaymentGatewayName;
  /**
   * SPLIT: the business's share goes straight to the business (Chapa subaccounts).
   * PLATFORM: everything lands with BOTA, which owes the business its share (telebirr, mock).
   */
  readonly settlement: 'SPLIT' | 'PLATFORM';
  createCheckout(input: CheckoutInput): Promise<Checkout>;
  verify(payment: {
    merchantReference: string;
    gatewayReference: string | null;
  }): Promise<VerifyResult>;
  refund(input: RefundInput): Promise<RefundResult>;
  /** Companies whose refunds finish later: how a sent refund went. */
  verifyRefund?(gatewayReference: string): Promise<RefundResult>;
}

/** The company answered with an error or didn't answer. `retryable`: worth trying again later. */
export class GatewayError extends Error {
  constructor(
    message: string,
    readonly retryable: boolean,
  ) {
    super(message);
    this.name = 'GatewayError';
  }
}

/** The payment companies this server can use, by name. Empty: payments are off. */
export type PaymentGateways = ReadonlyMap<PaymentGatewayName, PaymentGateway>;

const REFERENCE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

/** A fresh reference for a payment or refund: prefix + random, letters and digits, 20 long. */
export function newPaymentReference(prefix: 'P' | 'R', random: (n: number) => number): string {
  let code = prefix;
  while (code.length < 20) code += REFERENCE_ALPHABET.charAt(random(REFERENCE_ALPHABET.length));
  return code;
}
