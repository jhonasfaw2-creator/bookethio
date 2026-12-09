import { afterAll, beforeAll, expect, test } from 'vitest';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';

let t: TestApp;
beforeAll(async () => {
  t = await buildTestApp();
});
afterAll(async () => {
  await t.close();
});

test('the privacy policy is a public web page the store listings can link to', async () => {
  const res = await t.app.inject({ method: 'GET', url: '/legal/privacy' });
  expect(res.statusCode).toBe(200);
  expect(res.headers['content-type']).toMatch(/^text\/html/);
  expect(res.body).toContain('<h1>BookEthio Privacy Policy</h1>');
  expect(res.body).toContain('under 13');
  expect(res.body).toContain('<meta name="viewport"');
});

test('the terms are served the same way', async () => {
  const res = await t.app.inject({ method: 'GET', url: '/legal/terms' });
  expect(res.statusCode).toBe(200);
  expect(res.body).toContain('<h1>BookEthio Terms of Service</h1>');
});

test('any other page is not found', async () => {
  const res = await t.app.inject({ method: 'GET', url: '/legal/secrets' });
  expect(res.statusCode).toBe(404);
});

test('the account deletion page names the app and explains how to delete', async () => {
  // Google Play asks for a web link, outside the app, where people can ask for deletion.
  const res = await t.app.inject({ method: 'GET', url: '/legal/delete-account' });
  expect(res.statusCode).toBe(200);
  expect(res.body).toContain('<h1>Delete your BookEthio account</h1>');
  expect(res.body).toContain('Delete account');
});
