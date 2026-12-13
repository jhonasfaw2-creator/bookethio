import { describe, expect, test } from 'vitest';
import { ConfigError, loadConfig } from './config.js';

const valid = {
  DATABASE_URL: 'postgres://u:p@localhost:5432/db',
  JWT_SECRET: 'x'.repeat(32),
};

function issuesOf(env: Record<string, string | undefined>): string[] {
  try {
    loadConfig(env);
  } catch (err) {
    if (err instanceof ConfigError) return err.issues;
    throw err;
  }
  throw new Error('expected loadConfig to throw');
}

describe('loadConfig', () => {
  test('applies defaults for optional settings', () => {
    const config = loadConfig(valid);
    expect(config).toMatchObject({
      nodeEnv: 'development',
      port: 3000,
      host: '0.0.0.0',
      accessTokenTtl: '30d',
      refreshTokenTtl: '60d',
      smsProvider: 'mock',
      logLevel: 'info',
      corsOrigins: [],
    });
  });

  test('parses PORT as a number and rejects non-numbers', () => {
    expect(loadConfig({ ...valid, PORT: '8080' }).port).toBe(8080);
    expect(issuesOf({ ...valid, PORT: 'abc' }).some((i) => i.startsWith('PORT:'))).toBe(true);
  });

  test('reports every problem at once', () => {
    const issues = issuesOf({ JWT_SECRET: 'short' });
    expect(issues).toHaveLength(2);
    expect(issues.some((i) => i.startsWith('DATABASE_URL:'))).toBe(true);
    expect(issues.some((i) => i.startsWith('JWT_SECRET:'))).toBe(true);
  });

  test('refuses mock SMS in production', () => {
    const issues = issuesOf({ ...valid, NODE_ENV: 'production', SMS_PROVIDER: 'mock' });
    expect(issues.some((i) => i.includes('mock SMS is not allowed in production'))).toBe(true);
  });

  test('splits and trims CORS_ORIGINS', () => {
    const config = loadConfig({ ...valid, CORS_ORIGINS: 'https://a.et, https://b.et' });
    expect(config.corsOrigins).toEqual(['https://a.et', 'https://b.et']);
  });
});

describe('push notification key', () => {
  const key = {
    type: 'service_account',
    project_id: 'bota-test',
    client_email: 'push@bota-test.iam.gserviceaccount.com',
    private_key: 'not-a-real-key',
  };

  test('push is off without a key', () => {
    expect(loadConfig(valid).fcmServiceAccount).toBeUndefined();
  });

  test('reads the key file as JSON or as base64', () => {
    for (const raw of [JSON.stringify(key), Buffer.from(JSON.stringify(key)).toString('base64')]) {
      expect(loadConfig({ ...valid, FCM_SERVICE_ACCOUNT: raw }).fcmServiceAccount).toEqual({
        project_id: 'bota-test',
        client_email: key.client_email,
        private_key: 'not-a-real-key',
      });
    }
  });

  test('refuses something that is not a service-account key', () => {
    expect(issuesOf({ ...valid, FCM_SERVICE_ACCOUNT: '{"hello":1}' })).toEqual([
      'FCM_SERVICE_ACCOUNT: must be a Firebase service-account key (JSON, or JSON in base64)',
    ]);
  });
});

describe('payments', () => {
  test('are off by default, with BOTA taking 10% and a 15-minute hold', () => {
    expect(loadConfig(valid).payments).toEqual({
      mock: false,
      publicBaseUrl: undefined,
      platformFeePercent: 10,
      holdMinutes: 15,
    });
  });

  test('mock payments need the public address the checkout page links back to', () => {
    expect(issuesOf({ ...valid, PAYMENTS_MOCK: 'true' })).toEqual([
      'PUBLIC_BASE_URL: is required when payments are on (checkout pages and webhooks link back to it)',
    ]);
    expect(
      loadConfig({ ...valid, PAYMENTS_MOCK: 'true', PUBLIC_BASE_URL: 'http://localhost:3000/' })
        .payments,
    ).toMatchObject({ mock: true, publicBaseUrl: 'http://localhost:3000' });
  });

  test('mock payments are refused in production', () => {
    expect(
      issuesOf({
        ...valid,
        NODE_ENV: 'production',
        SMS_PROVIDER: undefined,
        PAYMENTS_MOCK: 'true',
        PUBLIC_BASE_URL: 'https://api.bota.et',
      }),
    ).toContain('PAYMENTS_MOCK: mock payments are not allowed in production');
  });

  test('chapa needs its webhook secret and an https address; production needs a live key', () => {
    expect(issuesOf({ ...valid, CHAPA_SECRET_KEY: 'sk_wrong' })).toContain(
      'CHAPA_SECRET_KEY: must be a Chapa secret key (CHAPA_TEST_… or CHAPA_LIVE_…)',
    );
    expect(
      issuesOf({ ...valid, CHAPA_SECRET_KEY: 'CHAPA_TEST_x', PUBLIC_BASE_URL: 'http://x.test' }),
    ).toEqual([
      'CHAPA_WEBHOOK_SECRET: is required with CHAPA_SECRET_KEY (it proves webhooks come from Chapa)',
      'PUBLIC_BASE_URL: must be an https address for Chapa (return and webhook links)',
    ]);
    expect(
      issuesOf({
        ...valid,
        NODE_ENV: 'production',
        SMS_PROVIDER: undefined,
        CHAPA_SECRET_KEY: 'CHAPA_TEST_x',
        CHAPA_WEBHOOK_SECRET: 'w',
        PUBLIC_BASE_URL: 'https://api.bota.et',
      }),
    ).toContain('CHAPA_SECRET_KEY: production needs a live key (CHAPA_LIVE_…)');
    const on = loadConfig({
      ...valid,
      CHAPA_SECRET_KEY: 'CHAPA_TEST_x',
      CHAPA_WEBHOOK_SECRET: 'w',
      PUBLIC_BASE_URL: 'https://api.bota.et',
    });
    expect(on.payments.chapa).toEqual({ secretKey: 'CHAPA_TEST_x', webhookSecret: 'w' });
    expect(loadConfig({ ...valid, CHAPA_SECRET_KEY: '' }).payments.chapa).toBeUndefined();
  });
});

describe('sms', () => {
  test('mock by default; a real company needs its token (and AfroMessage a sender name)', () => {
    expect(loadConfig(valid).sms).toBeUndefined();
    expect(issuesOf({ ...valid, SMS_PROVIDER: 'afromessage' }).join('\n')).toContain(
      'AFROMESSAGE_TOKEN',
    );
    // Testing may go without a sender name; production may not.
    expect(
      loadConfig({ ...valid, SMS_PROVIDER: 'afromessage', AFROMESSAGE_TOKEN: 'tok_xxxxxxxx' }).sms,
    ).toMatchObject({ sender: undefined });
    expect(
      issuesOf({
        ...valid,
        NODE_ENV: 'production',
        SMS_PROVIDER: 'afromessage',
        AFROMESSAGE_TOKEN: 'tok_xxxxxxxx',
      }).join('\n'),
    ).toContain('AFROMESSAGE_SENDER');
    expect(issuesOf({ ...valid, SMS_PROVIDER: 'geezsms' }).join('\n')).toContain('GEEZSMS_TOKEN');
    expect(
      loadConfig({
        ...valid,
        SMS_PROVIDER: 'afromessage',
        AFROMESSAGE_TOKEN: 'tok_xxxxxxxx', // fake
        AFROMESSAGE_SENDER: 'BOTA',
      }).sms,
    ).toEqual({
      provider: 'afromessage',
      token: 'tok_xxxxxxxx',
      sender: 'BOTA',
      identifierId: undefined,
    });
    expect(
      loadConfig({ ...valid, SMS_PROVIDER: 'geezsms', GEEZSMS_TOKEN: 'tok_xxxxxxxx' }).sms,
    ).toEqual({ provider: 'geezsms', token: 'tok_xxxxxxxx', shortcodeId: undefined });
  });

  test('a real company is accepted in production; mock is not', () => {
    const prod = { ...valid, NODE_ENV: 'production' };
    expect(issuesOf(prod).join('\n')).toContain('SMS_PROVIDER');
    expect(
      loadConfig({ ...prod, SMS_PROVIDER: 'geezsms', GEEZSMS_TOKEN: 'tok_xxxxxxxx' }).smsProvider,
    ).toBe('geezsms');
  });
});

describe('store review sign-in', () => {
  test('off unless both the number and the code are set', () => {
    expect(loadConfig(valid).storeReview).toBeUndefined();
    expect(
      loadConfig({ ...valid, STORE_REVIEW_PHONE: '+251900000777', STORE_REVIEW_CODE: '480317' })
        .storeReview,
    ).toEqual({ phone: '+251900000777', code: '480317' });
    expect(issuesOf({ ...valid, STORE_REVIEW_PHONE: '+251900000777' })).toContain(
      'STORE_REVIEW_CODE: is required with STORE_REVIEW_PHONE',
    );
  });
  test('refuses an easy code and a number that is not Ethiopian', () => {
    expect(
      issuesOf({ ...valid, STORE_REVIEW_PHONE: '+251900000777', STORE_REVIEW_CODE: '111111' }),
    ).toContain('STORE_REVIEW_CODE: pick a code that is hard to guess');
    expect(
      issuesOf({ ...valid, STORE_REVIEW_PHONE: '+15551234567', STORE_REVIEW_CODE: '480317' }),
    ).toContain('STORE_REVIEW_PHONE: must look like +2519XXXXXXXX');
  });
});
