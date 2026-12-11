import { describe, expect, test } from 'vitest';
import { testConfig } from '../../test/helpers/config.js';
import {
  AfroMessageSender,
  GeezSmsSender,
  otpText,
  SmsError,
  smsSenderFromConfig,
  toLocalE164,
} from './sms-providers.js';

const TOKEN = 'tok_xxxxxxxx'; // fake

/** Records each request and answers with the given status and JSON. */
function fakeFetch(status: number, json: unknown) {
  const calls: { url: string; init: RequestInit | undefined }[] = [];
  const fn = (input: string | URL | Request, init?: RequestInit) => {
    calls.push({ url: input instanceof Request ? input.url : input.toString(), init });
    return Promise.resolve(
      new Response(JSON.stringify(json), {
        status,
        headers: { 'content-type': 'application/json' },
      }),
    );
  };
  const typed: typeof fetch = fn;
  return { fetch: typed, calls };
}

const failing = (err: Error) => (() => Promise.reject(err)) as unknown as typeof fetch;

describe('message and number format', () => {
  test('the code message says what it is, how long it lasts, not to share it', () => {
    expect(otpText('482913', 5)).toBe(
      '482913 is your BOTA code. It expires in 5 minutes. Never share it.',
    );
  });

  test('numbers go without the plus', () => {
    expect(toLocalE164('+251911223344')).toBe('251911223344');
  });
});

describe('AfroMessage', () => {
  const sender = (f: typeof fetch, identifierId?: string) =>
    new AfroMessageSender({ token: TOKEN, sender: 'BOTA', identifierId }, 5, f);

  test('sends with the Bearer token, sender, identifier and number', async () => {
    const f = fakeFetch(200, {
      acknowledge: 'success',
      response: { status: 'Send in progress...' },
    });
    await sender(f.fetch, 'e80ad9d8').sendOtp('+251911223344', '482913');
    const call = f.calls[0];
    const url = new URL(call?.url ?? '');
    expect(url.origin + url.pathname).toBe('https://api.afromessage.com/api/send');
    expect(url.searchParams.get('from')).toBe('e80ad9d8');
    expect(url.searchParams.get('sender')).toBe('BOTA');
    expect(url.searchParams.get('to')).toBe('251911223344');
    expect(url.searchParams.get('message')).toBe(otpText('482913', 5));
    expect(new Headers(call?.init?.headers).get('authorization')).toBe(`Bearer ${TOKEN}`);
  });

  test('leaves out the identifier when none is set', async () => {
    const f = fakeFetch(200, { acknowledge: 'success' });
    await sender(f.fetch).sendText('+251911223344', 'Reminder');
    expect(new URL(f.calls[0]?.url ?? '').searchParams.has('from')).toBe(false);
    const testing = fakeFetch(200, { acknowledge: 'success' });
    await new AfroMessageSender({ token: TOKEN }, 5, testing.fetch).sendText('+251911223344', 'x');
    expect(new URL(testing.calls[0]?.url ?? '').searchParams.has('sender')).toBe(false);
  });

  test('an error answer fails without leaking the token or the full number', async () => {
    const f = fakeFetch(200, { acknowledge: 'error', response: { errors: ['bad sender'] } });
    const err = await sender(f.fetch)
      .sendOtp('+251911223344', '482913')
      .catch((e: unknown) => e);
    expect(err).toBeInstanceOf(SmsError);
    const message = (err as Error).message;
    expect(message).not.toContain(TOKEN);
    expect(message).not.toContain('911223344');
    expect(message).not.toContain('482913');
    expect(message).toContain('bad sender');
  });

  test("keeps AfroMessage's reason, with numbers hidden", async () => {
    const f = fakeFetch(200, {
      acknowledge: 'error',
      response: { errors: ['+251911223344 is unverified contact number.'] },
    });
    await expect(sender(f.fetch).sendText('+251911223344', 'x')).rejects.toThrow(
      /: <phone> is unverified contact number\.$/,
    );
  });

  test('a refused request or a network failure fails', async () => {
    await expect(sender(fakeFetch(401, {}).fetch).sendText('+251911223344', 'x')).rejects.toThrow(
      SmsError,
    );
    await expect(
      sender(failing(new TypeError('fetch failed'))).sendText('+251911223344', 'x'),
    ).rejects.toThrow(/unreachable/);
    const timeout = Object.assign(new Error('timeout'), { name: 'TimeoutError' });
    await expect(sender(failing(timeout)).sendText('+251911223344', 'x')).rejects.toThrow(
      /timed out/,
    );
  });
});

describe('GeezSMS', () => {
  const sender = (f: typeof fetch, shortcodeId?: string) =>
    new GeezSmsSender({ token: TOKEN, shortcodeId }, 5, f);

  test('posts the token, number, message and short code as a form', async () => {
    const f = fakeFetch(200, { error: false, msg: 'success' });
    await sender(f.fetch, '12').sendOtp('+251911223344', '482913');
    const call = f.calls[0];
    expect(call?.url).toBe('https://api.geezsms.com/api/v1/sms/send');
    expect(call?.init?.method).toBe('POST');
    const form = call?.init?.body as URLSearchParams;
    expect(form.get('token')).toBe(TOKEN);
    expect(form.get('phone')).toBe('251911223344');
    expect(form.get('msg')).toBe(otpText('482913', 5));
    expect(form.get('shortcode_id')).toBe('12');
  });

  test('keeps a long message under the limit', async () => {
    const f = fakeFetch(200, {});
    await sender(f.fetch).sendText('+251911223344', 'x'.repeat(500));
    const form = f.calls[0]?.init?.body as URLSearchParams;
    expect(form.get('msg')).toHaveLength(GeezSmsSender.MAX_LENGTH);
    expect(form.has('shortcode_id')).toBe(false);
  });

  test('an error answer or status fails', async () => {
    await expect(
      sender(fakeFetch(200, { error: true, msg: 'Invalid token' }).fetch).sendText(
        '+251911223344',
        'x',
      ),
    ).rejects.toThrow(SmsError);
    await expect(sender(fakeFetch(500, {}).fetch).sendText('+251911223344', 'x')).rejects.toThrow(
      SmsError,
    );
  });
});

describe('smsSenderFromConfig', () => {
  test('picks the configured company, or none for mock', () => {
    expect(smsSenderFromConfig(testConfig, 5)).toBeNull();
    expect(
      smsSenderFromConfig(
        {
          ...testConfig,
          sms: { provider: 'afromessage', token: TOKEN, sender: 'BOTA', identifierId: undefined },
        },
        5,
      ),
    ).toBeInstanceOf(AfroMessageSender);
    expect(
      smsSenderFromConfig(
        { ...testConfig, sms: { provider: 'geezsms', token: TOKEN, shortcodeId: undefined } },
        5,
      ),
    ).toBeInstanceOf(GeezSmsSender);
  });
});
