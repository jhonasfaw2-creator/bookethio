import { Script } from 'node:vm';
import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { businesses, users } from '../../db/schema.js';
import {
  buildTestApp,
  testConfig,
  type TestApp,
  workerDatabaseUrl,
} from '../../../test/helpers/app.js';
import { providerWithServices } from '../../../test/helpers/bookings.js';
import { resetDb } from '../../../test/helpers/db.js';
import { bearer } from '../../../test/helpers/users.js';
import { BOOK_SCRIPT } from './book-script.js';
import { escapeHtml } from './routes.js';

const FINGERPRINT = Array.from({ length: 32 }, () => 'AB').join(':');

let t: TestApp;
beforeAll(async () => {
  t = await buildTestApp({
    config: {
      ...testConfig,
      databaseUrl: workerDatabaseUrl(),
      androidApp: { packageName: 'com.bota.app', certFingerprints: [FINGERPRINT] },
      payments: { ...testConfig.payments, publicBaseUrl: 'https://bota.test' },
    },
  });
});
afterAll(async () => {
  await t.close();
});
beforeEach(async () => {
  await resetDb(t.db);
});

const page = (slug: string) => t.app.inject({ method: 'GET', url: `/b/${slug}` });

describe('share links', () => {
  test('the business shows its link; the page has its services and a link preview', async () => {
    const p = await providerWithServices(t);
    const mine = await t.app.inject({
      method: 'GET',
      url: '/providers/me',
      headers: bearer(p.token),
    });
    expect(mine.json()).toMatchObject({
      slug: 'abebe-barber',
      shareUrl: 'https://bota.test/b/abebe-barber',
    });

    const res = await page('abebe-barber');
    expect(res.statusCode).toBe(200);
    expect(res.headers['content-type']).toContain('text/html');
    expect(res.body).toContain('<meta property="og:title" content="Abebe Barber · Book on BOTA">');
    expect(res.body).toContain(
      '<meta property="og:url" content="https://bota.test/b/abebe-barber">',
    );
    expect(res.body).toContain('Haircut');
    expect(res.body).toContain('ETB 150');
    expect(res.body).toContain('href="bota://b/abebe-barber"');
    expect(res.body).toContain('id=com.bota.app');
  });

  test('after a scan the page offers booking here or getting the app', async () => {
    const p = await providerWithServices(t);
    const res = await page('abebe-barber');
    expect(res.body).toContain('Two ways to book');
    expect(res.body).toContain('Book now, here');
    expect(res.body).toContain('Get the BOTA app');
    expect(res.body).toContain(`data-provider="${p.business.id}"`);
    expect(res.body).toContain(`data-service="${p.haircutId}"`);
    // The only script is the same-origin file; helmet's CSP blocks inline scripts.
    expect(res.body.match(/<script\b[^>]*>/g)).toEqual(['<script src="/b/book.js" defer>']);
    expect(res.headers['content-security-policy']).toContain("script-src 'self'");

    const js = await t.app.inject({ method: 'GET', url: '/b/book.js' });
    expect(js.statusCode).toBe(200);
    expect(js.headers['content-type']).toContain('text/javascript');
    expect(js.body).toBe(BOOK_SCRIPT);
  });

  test('the booking script is valid JavaScript and uses only existing API paths', () => {
    expect(() => new Script(BOOK_SCRIPT)).not.toThrow(); // parses, never runs
    for (const path of [
      '/availability?days=14&serviceId=',
      "'/auth/otp/send'",
      "'/auth/otp/verify'",
      "'/auth/complete-profile'",
      "'/bookings'",
      "'/payments/methods'",
      "'/pay'",
    ]) {
      expect(BOOK_SCRIPT).toContain(path);
    }
  });

  test('the app finds a business by its link name', async () => {
    const p = await providerWithServices(t);
    const res = await t.app.inject({ method: 'GET', url: '/providers/by-slug/Abebe-Barber' });
    expect(res.statusCode).toBe(200);
    expect(res.json()).toMatchObject({ id: p.business.id, name: 'Abebe Barber' });
    const none = await t.app.inject({ method: 'GET', url: '/providers/by-slug/nobody' });
    expect(none.statusCode).toBe(404);
  });

  test("the owner's text can't inject HTML", async () => {
    const p = await providerWithServices(t);
    await t.db
      .update(businesses)
      .set({ name: '<script>alert(1)</script>', description: '"><img src=x onerror=alert(1)>' })
      .where(eq(businesses.id, p.business.id));
    const res = await page('abebe-barber');
    expect(res.body).not.toContain('<script>alert');
    expect(res.body).not.toContain('<img src=x');
    expect(res.body).toContain('&lt;script&gt;alert(1)&lt;/script&gt;');
  });

  test('hidden or unknown businesses and odd paths are not found', async () => {
    const p = await providerWithServices(t);
    await t.db.update(users).set({ isActive: false }).where(eq(users.id, p.owner.id));
    expect((await page('abebe-barber')).statusCode).toBe(404);
    expect((await page('nobody')).statusCode).toBe(404);
    expect((await page('a%20b')).statusCode).toBe(404);
    expect((await page('x'.repeat(61))).statusCode).toBe(404);
  });

  test('Android App Links file lists the app and its signing fingerprint', async () => {
    const res = await t.app.inject({ method: 'GET', url: '/.well-known/assetlinks.json' });
    expect(res.statusCode).toBe(200);
    expect(res.headers['content-type']).toContain('application/json');
    expect(res.json()).toEqual([
      {
        relation: ['delegate_permission/common.handle_all_urls'],
        target: {
          namespace: 'android_app',
          package_name: 'com.bota.app',
          sha256_cert_fingerprints: [FINGERPRINT],
        },
      },
    ]);
  });

  test('escapeHtml covers every special character', () => {
    expect(escapeHtml(`<a href="x" title='y'>&</a>`)).toBe(
      '&lt;a href=&quot;x&quot; title=&#39;y&#39;&gt;&amp;&lt;/a&gt;',
    );
  });
});

describe('without fingerprints', () => {
  test('there is no assetlinks file', async () => {
    const plain = await buildTestApp();
    const res = await plain.app.inject({ method: 'GET', url: '/.well-known/assetlinks.json' });
    expect(res.statusCode).toBe(404);
    await plain.close();
  });
});
