import { randomUUID } from 'node:crypto';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import type { User } from '../../db/schema.js';
import {
  notificationContract,
  notificationListContract,
  notificationPrefsContract,
} from '../../../test/contract/bookings.contract.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { resetDb } from '../../../test/helpers/db.js';
import { bearer, createUser, tokenFor } from '../../../test/helpers/users.js';
import { notify } from './service.js';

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

const send = (user: User, title = 'New booking') =>
  notify(
    t.db,
    {
      userId: user.id,
      type: 'BOOKING_REQUESTED',
      title,
      body: 'Haircut on Wed, Dec 9, 3:30 PM',
      bookingId: null,
    },
    t.clock.now(),
  );

async function signedIn() {
  const user = await createUser(t, { role: 'CUSTOMER', name: 'Sara' });
  return { user, headers: bearer(await tokenFor(t, user)) };
}

const list = async (headers: Record<string, string>, query = '') =>
  notificationListContract.parse(
    (await t.app.inject({ method: 'GET', url: `/me/notifications${query}`, headers })).json(),
  );
// The app sends `{}` as the body of every PATCH.
const patch = (headers: Record<string, string>, url: string) =>
  t.app.inject({ method: 'PATCH', url, headers, payload: {} });

describe('GET /me/notifications', () => {
  test('newest first, only mine, with an unread count over all of them', async () => {
    const { user, headers } = await signedIn();
    const other = await createUser(t, { role: 'CUSTOMER', name: 'Other' });
    await send(user, 'First');
    t.clock.advance(1000);
    await send(user, 'Second');
    await send(other, 'Not yours');

    const all = await list(headers);
    expect(all.notifications.map((n) => n.title)).toEqual(['Second', 'First']);
    expect(all.unreadCount).toBe(2);

    const page = await list(headers, '?limit=1');
    expect(page.notifications).toHaveLength(1);
    expect(page.unreadCount).toBe(2);
    expect((await list(headers, '?limit=1&offset=1')).notifications[0]?.title).toBe('First');
  });

  test('needs a token and a sensible page size', async () => {
    const { headers } = await signedIn();
    expect((await t.app.inject({ method: 'GET', url: '/me/notifications' })).statusCode).toBe(401);
    const bad = await t.app.inject({ method: 'GET', url: '/me/notifications?limit=101', headers });
    expect(bad.statusCode).toBe(400);
  });
});

describe('marking read', () => {
  test('marks one as read, and repeating keeps the first time', async () => {
    const { user, headers } = await signedIn();
    await send(user);
    const [n] = (await list(headers)).notifications;
    if (!n) throw new Error('no notification');

    const first = await patch(headers, `/me/notifications/${n.id}/read`);
    expect(first.statusCode).toBe(200);
    const read = notificationContract.parse(first.json());
    expect(read.readAt).not.toBeNull();

    t.clock.advance(60_000);
    const again = notificationContract.parse(
      (await patch(headers, `/me/notifications/${n.id}/read`)).json(),
    );
    expect(again.readAt).toBe(read.readAt);
    expect((await list(headers)).unreadCount).toBe(0);
  });

  test("someone else's notification, an unknown id or a bad id is not found", async () => {
    const { headers } = await signedIn();
    const other = await createUser(t, { role: 'CUSTOMER', name: 'Other' });
    await send(other);
    const otherHeaders = bearer(await tokenFor(t, other));
    const [theirs] = (await list(otherHeaders)).notifications;
    if (!theirs) throw new Error('no notification');

    for (const id of [theirs.id, randomUUID(), 'not-a-uuid']) {
      const res = await patch(headers, `/me/notifications/${id}/read`);
      expect(res.statusCode).toBe(404);
      expect(res.json()).toMatchObject({ code: 'NOT_FOUND' });
    }
    expect((await list(otherHeaders)).unreadCount).toBe(1);
  });

  test('read-all marks only my own', async () => {
    const { user, headers } = await signedIn();
    const other = await createUser(t, { role: 'CUSTOMER', name: 'Other' });
    await send(user);
    await send(user);
    await send(other);

    const res = await patch(headers, '/me/notifications/read-all');
    expect(res.statusCode).toBe(200);
    expect(res.json()).toEqual({ updated: 2 });
    expect((await list(headers)).unreadCount).toBe(0);
    expect((await list(bearer(await tokenFor(t, other)))).unreadCount).toBe(1);
  });
});

describe('preferences', () => {
  const url = '/me/notifications/preferences';

  test('are on by default, and turning them off stops new notifications', async () => {
    const { user, headers } = await signedIn();
    const initial = await t.app.inject({ method: 'GET', url, headers });
    expect(notificationPrefsContract.parse(initial.json())).toEqual({
      inAppNotificationsEnabled: true,
    });

    const off = await t.app.inject({
      method: 'PUT',
      url,
      headers,
      payload: { inAppNotificationsEnabled: false },
    });
    expect(notificationPrefsContract.parse(off.json())).toEqual({
      inAppNotificationsEnabled: false,
    });
    await send(user);
    expect((await list(headers)).notifications).toHaveLength(0);

    await t.app.inject({
      method: 'PUT',
      url,
      headers,
      payload: { inAppNotificationsEnabled: true },
    });
    await send(user);
    expect((await list(headers)).notifications).toHaveLength(1);
  });

  test('a missing or wrong value is a validation error', async () => {
    const { headers } = await signedIn();
    for (const payload of [{}, { inAppNotificationsEnabled: 'no' }]) {
      const res = await t.app.inject({ method: 'PUT', url, headers, payload });
      expect(res.statusCode).toBe(400);
    }
  });
});
