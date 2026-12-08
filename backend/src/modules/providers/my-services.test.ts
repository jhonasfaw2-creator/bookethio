import { randomUUID } from 'node:crypto';
import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { services } from '../../db/schema.js';
import {
  myServiceContract,
  myServicesContract,
} from '../../../test/contract/providers.contract.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { resetDb } from '../../../test/helpers/db.js';
import { createBusiness } from '../../../test/helpers/providers.js';
import { bearer, createUser, tokenFor } from '../../../test/helpers/users.js';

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

const url = '/providers/me/services';
const list = async (token: string) =>
  myServicesContract.parse(
    (await t.app.inject({ method: 'GET', url, headers: bearer(token) })).json(),
  ).services;
const add = (token: string, payload: Record<string, unknown>) =>
  t.app.inject({ method: 'POST', url, headers: bearer(token), payload });
const edit = (token: string, id: string, payload: Record<string, unknown>) =>
  t.app.inject({ method: 'PATCH', url: `${url}/${id}`, headers: bearer(token), payload });
// The app sends Content-Type: application/json on DELETE too, with no body.
const remove = (token: string, id: string) =>
  t.app.inject({
    method: 'DELETE',
    url: `${url}/${id}`,
    headers: { ...bearer(token), 'content-type': 'application/json' },
  });

describe('provider services', () => {
  test('adds a service with an exact price', async () => {
    const { token } = await createBusiness(t, { services: [] });
    const res = await add(token, { name: 'Haircut', durationMins: 45, priceETB: 150.5 });
    expect(res.statusCode).toBe(201);
    const svc = myServiceContract.parse(res.json());
    expect(svc).toMatchObject({
      name: 'Haircut',
      durationMins: 45,
      priceETB: 150.5,
      isActive: true,
    });
    const [row] = await t.db.select().from(services).where(eq(services.id, svc.id));
    expect(row?.priceSantim).toBe(15050);
  });

  test('a float sum price is stored as exact santim', async () => {
    const { token } = await createBusiness(t, { services: [] });
    const svc = myServiceContract.parse(
      (await add(token, { name: 'Wash', durationMins: 30, priceETB: 0.1 + 0.2 })).json(),
    );
    expect(svc.priceETB).toBe(0.3);
  });

  test.each([
    ['durationMins', { durationMins: 4 }],
    ['durationMins', { durationMins: 481 }],
    ['priceETB', { priceETB: -1 }],
    ['name', { name: '  ' }],
  ])('bad %s is a 400', async (field, override) => {
    const { token } = await createBusiness(t);
    const res = await add(token, { name: 'Haircut', durationMins: 30, priceETB: 100, ...override });
    expect(res.statusCode).toBe(400);
    expect(Object.keys(res.json<{ details: object }>().details)).toContain(field);
  });

  test('lists active and paused services, oldest first; edits apply', async () => {
    const { token } = await createBusiness(t, {
      services: [{ name: 'A', durationMins: 30, priceETB: 100 }],
    });
    t.clock.advance(1000);
    const b = myServiceContract.parse(
      (await add(token, { name: 'B', durationMins: 60, priceETB: 200 })).json(),
    );
    const res = await edit(token, b.id, { isActive: false, name: 'B2', priceETB: 250 });
    expect(res.statusCode).toBe(200);
    expect(myServiceContract.parse(res.json())).toMatchObject({
      name: 'B2',
      isActive: false,
      priceETB: 250,
    });
    expect((await list(token)).map((s) => [s.name, s.isActive])).toEqual([
      ['A', true],
      ['B2', false],
    ]);
  });

  test('description and duration can be set, changed and cleared', async () => {
    const { token } = await createBusiness(t, { services: [] });
    const svc = myServiceContract.parse(
      (
        await add(token, {
          name: 'Massage',
          durationMins: 60,
          priceETB: 500,
          description: 'Relaxing',
        })
      ).json(),
    );
    expect(svc.description).toBe('Relaxing');
    const changed = myServiceContract.parse(
      (await edit(token, svc.id, { durationMins: 90, description: '' })).json(),
    );
    expect(changed).toMatchObject({
      durationMins: 90,
      description: null,
      name: 'Massage',
      priceETB: 500,
    });
    const empty = myServiceContract.parse(
      (await add(token, { name: 'X', durationMins: 30, priceETB: 1, description: '' })).json(),
    );
    expect(empty.description).toBeNull();
  });

  test('deleting hides the service but keeps the row for booking history', async () => {
    const { token } = await createBusiness(t);
    const [first] = await list(token);
    if (!first) throw new Error('no service');
    const res = await remove(token, first.id);
    expect(res.statusCode).toBe(204);
    expect((await list(token)).map((s) => s.id)).not.toContain(first.id);
    expect((await edit(token, first.id, { name: 'X' })).statusCode).toBe(404);
    expect((await remove(token, first.id)).statusCode).toBe(404);
    const [row] = await t.db.select().from(services).where(eq(services.id, first.id));
    expect(row?.deletedAt).not.toBeNull();
    expect(row?.isActive).toBe(false);
  });

  test("one provider cannot touch another's services", async () => {
    const a = await createBusiness(t);
    const b = await createBusiness(t);
    const [aService] = await list(a.token);
    if (!aService) throw new Error('no service');
    expect((await edit(b.token, aService.id, { name: 'Hacked' })).statusCode).toBe(404);
    expect((await remove(b.token, aService.id)).statusCode).toBe(404);
    expect((await edit(b.token, 'not-a-uuid', { name: 'X' })).statusCode).toBe(404);
    expect((await edit(b.token, randomUUID(), { name: 'X' })).statusCode).toBe(404);
  });

  test('a provider without a business is told to set one up', async () => {
    const owner = await createUser(t, { role: 'PROVIDER' });
    const token = await tokenFor(t, owner);
    const res = await t.app.inject({ method: 'GET', url, headers: bearer(token) });
    expect(res.statusCode).toBe(404);
    expect(res.json()).toMatchObject({ code: 'BUSINESS_NOT_FOUND' });
    expect((await add(token, { name: 'A', durationMins: 30, priceETB: 1 })).json()).toMatchObject({
      code: 'BUSINESS_NOT_FOUND',
    });
  });
});
