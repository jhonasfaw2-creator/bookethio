import { maskPhone } from './logger.js';

/** Sends text messages. Real Ethiopian SMS providers plug in here (step 7). */
export interface SmsSender {
  readonly kind: 'mock' | 'sms';
  sendOtp(phone: string, code: string): Promise<void>;
  /** Any other message, such as a booking reminder. */
  sendText(phone: string, text: string): Promise<void>;
}

/**
 * Development-only sender: writes the code to the log instead of sending an SMS.
 * Config refuses mock SMS in production, so codes are never logged there.
 */
export class MockSmsSender implements SmsSender {
  readonly kind = 'mock' as const;
  private readonly codes = new Map<string, string>();
  /** Every non-code message sent, in order. For tests. */
  readonly texts: { phone: string; text: string }[] = [];

  constructor(private readonly log: (msg: string) => void = () => undefined) {}

  sendOtp(phone: string, code: string): Promise<void> {
    this.codes.set(phone, code);
    this.log(`[mock SMS] login code for ${maskPhone(phone)}: ${code}`);
    return Promise.resolve();
  }

  sendText(phone: string, text: string): Promise<void> {
    this.texts.push({ phone, text });
    this.log(`[mock SMS] to ${maskPhone(phone)}: ${text}`);
    return Promise.resolve();
  }

  /** The last code sent to a phone. For tests. */
  lastCodeFor(phone: string): string | undefined {
    return this.codes.get(phone);
  }
}
