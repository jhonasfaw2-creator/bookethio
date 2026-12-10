import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { resetDb } from '../../../test/helpers/db.js';
import { createBusiness } from '../../../test/helpers/providers.js';
import { bearer } from '../../../test/helpers/users.js';

let t: TestApp;
beforeAll(async () => {
  t = await buildTestApp();
});
afterAll(async () => {
  await t.close();
});
beforeEach(async () => {
  await resetDb(t.db);
});

const POLICY = 'Please come 10 minutes early. Late arrivals may get a shorter service.';
const edit = (token: string, payload: object) =>
  t.app.inject({ method: 'PATCH', url: '/providers/me', headers: bearer(token), payload });
const publicProfile = (id: string) =>
  t.app
    .inject({ method: 'GET', url: `/providers/${id}` })
    .then((r) => r.json<Record<string, unknown>>());

describe('cancellation policy', () => {
  test('none until the owner writes one', async () => {
    const p = await createBusiness(t);
    expect(p.business).toMatchObject({ cancellationPolicy: null });
    expect(await publicProfile(p.business.id)).toMatchObject({ cancellationPolicy: null });
  });

  test('the owner writes it and customers see it on the profile', async () => {
    const p = await createBusiness(t);
    const res = await edit(p.token, { cancellationPolicy: `  ${POLICY}  ` });
    expect(res.statusCode).toBe(200);
    expect(res.json()).toMatchObject({ cancellationPolicy: POLICY });
    expect(await publicProfile(p.business.id)).toMatchObject({ cancellationPolicy: POLICY });
  });

  test('an empty text removes it', async () => {
    const p = await createBusiness(t);
    await edit(p.token, { cancellationPolicy: POLICY });
    const res = await edit(p.token, { cancellationPolicy: '   ' });
    expect(res.json()).toMatchObject({ cancellationPolicy: null });
  });

  test('at most 500 characters', async () => {
    const p = await createBusiness(t);
    const res = await edit(p.token, { cancellationPolicy: 'x'.repeat(501) });
    expect(res.statusCode).toBe(400);
  });
});
