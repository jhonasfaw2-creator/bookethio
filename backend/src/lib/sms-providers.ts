import { maskPhone } from './logger.js';
import type { Config } from '../config.js';
import type { SmsSender } from './sms.js';

type Fetch = typeof fetch;

/** Sending failed; the message says why, never the token or the text. */
export class SmsError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'SmsError';
  }
}

const TIMEOUT_MS = 10_000;

/** The login code message. Short, says what it is for, and warns against sharing it. */
export const otpText = (code: string, minutes: number) =>
  `${code} is your BOTA code. It expires in ${String(minutes)} minutes. Never share it.`;

/** The company's own reason, for the log: phone numbers hidden, kept short. */
export function reasonOf(body: unknown): string {
  const errors = (body as { response?: { errors?: unknown } } | null)?.response?.errors;
  const first: unknown = Array.isArray(errors) ? (errors as unknown[])[0] : undefined;
  return typeof first === 'string' ? first.replace(/\+?\d{9,13}/g, '<phone>').slice(0, 200) : '';
}

/** Ethiopian SMS companies take numbers as 2519…/2517…, without the plus. */
export const toLocalE164 = (phone: string) => phone.replace(/^\+/, '');

/** Common work for the real senders: the code message, timeouts and readable failures. */
abstract class HttpSmsSender implements SmsSender {
  readonly kind = 'sms' as const;
  protected readonly fetch: Fetch;

  constructor(
    protected readonly otpMinutes: number,
    fetchImpl?: Fetch,
  ) {
    this.fetch = fetchImpl ?? fetch;
  }

  sendOtp(phone: string, code: string): Promise<void> {
    return this.sendText(phone, otpText(code, this.otpMinutes));
  }

  abstract sendText(phone: string, text: string): Promise<void>;

  protected async call(name: string, phone: string, request: () => Promise<Response>) {
    let res: Response;
    try {
      res = await request();
    } catch (err) {
      const why = err instanceof Error && err.name === 'TimeoutError' ? 'timed out' : 'unreachable';
      throw new SmsError(`${name} ${why} sending to ${maskPhone(phone)}`);
    }
    let body: unknown = null;
    try {
      body = await res.json();
    } catch {
      // A non-JSON answer is judged on its status alone.
    }
    return { status: res.status, body };
  }
}

/**
 * AfroMessage (afromessage.com/developers): `GET https://api.afromessage.com/api/send` with a
 * Bearer token; `from` is the identifier id, `sender` the verified sender name. The answer's
 * `acknowledge` is "success" or "error".
 */
export class AfroMessageSender extends HttpSmsSender {
  constructor(
    private readonly opts: {
      token: string;
      sender?: string | undefined;
      identifierId?: string | undefined;
    },
    otpMinutes: number,
    fetchImpl?: Fetch,
  ) {
    super(otpMinutes, fetchImpl);
  }

  async sendText(phone: string, text: string): Promise<void> {
    const url = new URL('https://api.afromessage.com/api/send');
    if (this.opts.identifierId) url.searchParams.set('from', this.opts.identifierId);
    // No sender: AfroMessage's own name, allowed only while testing.
    if (this.opts.sender) url.searchParams.set('sender', this.opts.sender);
    url.searchParams.set('to', toLocalE164(phone));
    url.searchParams.set('message', text);
    const { status, body } = await this.call('AfroMessage', phone, () =>
      this.fetch(url, {
        headers: { authorization: `Bearer ${this.opts.token}` },
        signal: AbortSignal.timeout(TIMEOUT_MS),
      }),
    );
    const ack = (body as { acknowledge?: unknown } | null)?.acknowledge;
    if (status !== 200 || ack !== 'success') {
      throw new SmsError(
        `AfroMessage refused the message to ${maskPhone(phone)} (HTTP ${String(status)}, ${String(ack)}): ${reasonOf(body)}`,
      );
    }
  }
}

/**
 * GeezSMS (Postman docs linked from geezsms.com): `POST https://api.geezsms.com/api/v1/sms/send`
 * as form data with `token`, `phone` (2519…), `msg` (under 335 characters) and an optional
 * `shortcode_id`.
 */
export class GeezSmsSender extends HttpSmsSender {
  static readonly MAX_LENGTH = 334;

  constructor(
    private readonly opts: { token: string; shortcodeId?: string | undefined },
    otpMinutes: number,
    fetchImpl?: Fetch,
  ) {
    super(otpMinutes, fetchImpl);
  }

  async sendText(phone: string, text: string): Promise<void> {
    const form = new URLSearchParams({
      token: this.opts.token,
      phone: toLocalE164(phone),
      msg: text.slice(0, GeezSmsSender.MAX_LENGTH),
    });
    if (this.opts.shortcodeId) form.set('shortcode_id', this.opts.shortcodeId);
    const { status, body } = await this.call('GeezSMS', phone, () =>
      this.fetch('https://api.geezsms.com/api/v1/sms/send', {
        method: 'POST',
        body: form,
        signal: AbortSignal.timeout(TIMEOUT_MS),
      }),
    );
    const error = (body as { error?: unknown } | null)?.error;
    if (status !== 200 || (error !== undefined && error !== false)) {
      throw new SmsError(
        `GeezSMS refused the message to ${maskPhone(phone)} (HTTP ${String(status)})`,
      );
    }
  }
}

/** The configured SMS company, or null for the mock sender (development). */
export function smsSenderFromConfig(config: Config, otpMinutes: number): SmsSender | null {
  const sms = config.sms;
  if (!sms) return null;
  return sms.provider === 'afromessage'
    ? new AfroMessageSender(sms, otpMinutes)
    : new GeezSmsSender(sms, otpMinutes);
}
