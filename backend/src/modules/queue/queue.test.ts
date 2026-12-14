import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { bookings, notifications } from '../../db/schema.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { providerWithServices } from '../../../test/helpers/bookings.js';
import { resetDb } from '../../../test/helpers/db.js';
import { bearer, createUser, tokenFor } from '../../../test/helpers/users.js';

let t: TestApp;
beforeAll(async () => {
  t = await buildTestApp();
});
afterAll(async () => {
  await t.close();
});
beforeEach(async () => {
  t.clock.reset();
  await resetDb(t.db);
});

const req = (
  method: 'GET' | 'POST' | 'PATCH' | 'DELETE',
  url: string,
  token?: string,
  payload?: object,
) =>
  t.app.inject({
    method,
    url,
    headers: token ? bearer(token) : {},
    ...(payload ? { payload } : {}),
  });

async function openLine() {
  const p = await providerWithServices(t);
  await req('PATCH', '/providers/me/queue', p.token, { open: true });
  return p;
}
async function person(name: string) {
  const user = await createUser(t, { role: 'CUSTOMER', name });
  return { user, token: await tokenFor(t, user) };
}

describe('the live line', () => {
  test('people join in order and see their place and an estimated wait', async () => {
    const p = await openLine();
    const a = await person('Abel');
    const b = await person('Bethel');
    expect(
      (await req('POST', `/providers/${p.business.id}/queue`, a.token, { serviceId: p.haircutId }))
        .statusCode,
    ).toBe(201);
    t.clock.advance(60_000); // people join at different moments
    const joined = await req('POST', `/providers/${p.business.id}/queue`, b.token, {
      serviceId: p.haircutId,
    });
    expect(joined.json()).toMatchObject({ position: 2, waitMinutes: 30, status: 'WAITING' });
    const view = await req('GET', `/providers/${p.business.id}/queue`);
    expect(view.json()).toEqual({ open: true, waiting: 2, waitMinutes: 60 });
    // A second place in the same line is refused.
    const twice = await req('POST', `/providers/${p.business.id}/queue`, b.token, {
      serviceId: p.haircutId,
    });
    expect(twice.json<{ code: string }>().code).toBe('ALREADY_IN_LINE');
  });

  test('call tells the customer, seat gives them a real seat, leaving moves people up', async () => {
    const p = await openLine();
    const a = await person('Abel');
    const b = await person('Bethel');
    await req('POST', `/providers/${p.business.id}/queue`, a.token, { serviceId: p.haircutId });
    t.clock.advance(60_000); // people join at different moments
    await req('POST', `/providers/${p.business.id}/queue`, b.token, { serviceId: p.haircutId });
    const line = await req('GET', '/providers/me/queue', p.token);
    const [first] = line.json<{ entries: { id: string }[] }>().entries;

    await req('POST', `/providers/me/queue/${first?.id ?? ''}/call`, p.token);
    const [note] = await t.db
      .select()
      .from(notifications)
      .where(eq(notifications.userId, a.user.id));
    expect(note).toMatchObject({ type: 'QUEUE_CALLED', title: "It's your turn" });

    const seated = await req('POST', `/providers/me/queue/${first?.id ?? ''}/seat`, p.token);
    expect(seated.json<{ entries: unknown[] }>().entries).toHaveLength(1);
    const [booking] = await t.db.select().from(bookings).where(eq(bookings.customerId, a.user.id));
    expect(booking).toMatchObject({ status: 'IN_PROGRESS', source: 'QUEUE' });
    // The seated customer sees it in their bookings.
    const mine = await req('GET', '/me/bookings', a.token);
    expect(mine.json<{ bookings: unknown[] }>().bookings).toHaveLength(1);

    const places = await req('GET', '/me/queues', b.token);
    expect(places.json()).toMatchObject({ places: [{ position: 1, waitMinutes: 0 }] });
    const [bPlace] = places.json<{ places: { entryId: string }[] }>().places;
    expect((await req('DELETE', `/me/queues/${bPlace?.entryId ?? ''}`, b.token)).statusCode).toBe(
      204,
    );
    expect((await req('GET', `/providers/${p.business.id}/queue`)).json()).toMatchObject({
      waiting: 0,
    });
  });

  test('skipping someone tells them they missed it', async () => {
    const p = await openLine();
    const a = await person('Abel');
    await req('POST', `/providers/${p.business.id}/queue`, a.token, { serviceId: p.haircutId });
    const [first] = (await req('GET', '/providers/me/queue', p.token)).json<{
      entries: { id: string }[];
    }>().entries;
    await req('POST', `/providers/me/queue/${first?.id ?? ''}/skip`, p.token);
    const [note] = await t.db
      .select()
      .from(notifications)
      .where(eq(notifications.userId, a.user.id));
    expect(note?.type).toBe('QUEUE_SKIPPED');
  });

  test('a closed line, your own line, and someone else seating your customers are refused', async () => {
    const p = await providerWithServices(t);
    const a = await person('Abel');
    const closed = await req('POST', `/providers/${p.business.id}/queue`, a.token, {
      serviceId: p.haircutId,
    });
    expect(closed.json<{ code: string }>().code).toBe('QUEUE_CLOSED');
    await req('PATCH', '/providers/me/queue', p.token, { open: true });
    const own = await req('POST', `/providers/${p.business.id}/queue`, p.token, {
      serviceId: p.haircutId,
    });
    expect(own.json<{ code: string }>().code).toBe('OWN_BUSINESS');
    await req('POST', `/providers/${p.business.id}/queue`, a.token, { serviceId: p.haircutId });
    const [entry] = (await req('GET', '/providers/me/queue', p.token)).json<{
      entries: { id: string }[];
    }>().entries;
    const other = await providerWithServices(t);
    expect(
      (await req('POST', `/providers/me/queue/${entry?.id ?? ''}/seat`, other.token)).statusCode,
    ).toBe(404);
    expect(
      (
        await req('POST', `/providers/${p.business.id}/queue`, undefined, {
          serviceId: p.haircutId,
        })
      ).statusCode,
    ).toBe(401);
  });
});
