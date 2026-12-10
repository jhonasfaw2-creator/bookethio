import { eq, isNull } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { deviceTokens, notifications } from '../../db/schema.js';
import type { PushMessage, PushResult, PushSender } from '../../lib/push.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { resetDb } from '../../../test/helpers/db.js';
import { createUser } from '../../../test/helpers/users.js';
import { notify } from './service.js';
import { sendPushes } from './push.js';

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

/** Records every push; answers 'invalid-token' for tokens in `dead`. */
class FakePush implements PushSender {
  readonly enabled = true;
  readonly sent: { token: string; message: PushMessage }[] = [];
  constructor(private readonly dead: string[] = []) {}
  send(token: string, message: PushMessage): Promise<PushResult> {
    if (this.dead.includes(token)) return Promise.resolve('invalid-token');
    this.sent.push({ token, message });
    return Promise.resolve('sent');
  }
}

const quietLog = { error: () => undefined };
const run = (push: PushSender) => sendPushes({ db: t.db, push, log: quietLog }, t.clock.now());

async function personWithPhones(...tokens: string[]) {
  const user = await createUser(t, { role: 'CUSTOMER', name: 'Sara' });
  for (const token of tokens) {
    await t.db.insert(deviceTokens).values({ userId: user.id, token, platform: 'android' });
  }
  return user;
}
const tell = (userId: string, title = 'Booking confirmed') =>
  notify(
    t.db,
    { userId, type: 'BOOKING_CONFIRMED', title, body: 'See you soon.', bookingId: null },
    t.clock.now(),
  );

describe('push notifications', () => {
  test('each in-app notification is pushed to every phone of its person, once', async () => {
    const user = await personWithPhones('phone-a', 'phone-b');
    await tell(user.id);
    const push = new FakePush();
    expect(await run(push)).toBe(1);
    expect(push.sent.map((s) => s.token).sort()).toEqual(['phone-a', 'phone-b']);
    expect(push.sent[0]?.message).toMatchObject({
      title: 'Booking confirmed',
      body: 'See you soon.',
      data: { type: 'BOOKING_CONFIRMED' },
    });
    expect(await run(push)).toBe(0);
    expect(push.sent).toHaveLength(2);
  });

  test('people without a phone registered are skipped, not retried forever', async () => {
    const user = await personWithPhones();
    await tell(user.id);
    expect(await run(new FakePush())).toBe(1);
    expect(
      await t.db.select().from(notifications).where(isNull(notifications.pushedAt)),
    ).toHaveLength(0);
  });

  test('two servers at once still push each notification once', async () => {
    const user = await personWithPhones('phone-a');
    for (let i = 0; i < 5; i++) await tell(user.id, `n${String(i)}`);
    const push = new FakePush();
    await Promise.all([run(push), run(push), run(push)]);
    expect(push.sent).toHaveLength(5);
  });

  test('a phone the push service no longer knows is forgotten', async () => {
    const user = await personWithPhones('alive', 'dead');
    await tell(user.id);
    await run(new FakePush(['dead']));
    const left = await t.db.select().from(deviceTokens).where(eq(deviceTokens.userId, user.id));
    expect(left.map((d) => d.token)).toEqual(['alive']);
  });

  test('a notification older than an hour is not pushed late', async () => {
    const user = await personWithPhones('phone-a');
    await tell(user.id);
    t.clock.advance(61 * 60_000);
    const push = new FakePush();
    await run(push);
    expect(push.sent).toHaveLength(0);
  });

  test('a failing push is logged and the rest still go', async () => {
    const a = await personWithPhones('a');
    const b = await personWithPhones('b');
    await tell(a.id);
    await tell(b.id);
    const errors: unknown[] = [];
    const sent: string[] = [];
    const flaky: PushSender = {
      enabled: true,
      send: (token) => {
        if (token === 'a') return Promise.reject(new Error('timeout'));
        sent.push(token);
        return Promise.resolve('sent');
      },
    };
    await sendPushes(
      { db: t.db, push: flaky, log: { error: (o) => errors.push(o) } },
      t.clock.now(),
    );
    expect(sent).toEqual(['b']);
    expect(errors).toHaveLength(1);
  });

  test('with push not set up, nothing is claimed', async () => {
    const user = await personWithPhones('phone-a');
    await tell(user.id);
    const off: PushSender = { enabled: false, send: () => Promise.resolve('sent') };
    expect(await run(off)).toBe(0);
    expect(
      await t.db.select().from(notifications).where(isNull(notifications.pushedAt)),
    ).toHaveLength(1);
  });
});
