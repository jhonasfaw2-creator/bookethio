import { eq } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { notifications } from '../../db/schema.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { addisTime, insertBooking, providerWithServices } from '../../../test/helpers/bookings.js';
import { resetDb } from '../../../test/helpers/db.js';
import { bearer, createUser, tokenFor } from '../../../test/helpers/users.js';
import { sendComeBackReminders } from './service.js';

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
const notesOf = (userId: string) =>
  t.db.select().from(notifications).where(eq(notifications.userId, userId));

describe('loyalty card', () => {
  test('visits fill the card, the customer is told, the business hands over the reward', async () => {
    const p = await providerWithServices(t);
    await req('PATCH', '/providers/me', p.token, {
      loyalty: { every: 2, reward: 'a free haircut' },
    });
    const sara = await createUser(t, { role: 'CUSTOMER', name: 'Sara' });
    const token = await tokenFor(t, sara);
    await insertBooking(t, {
      businessId: p.business.id,
      serviceId: p.haircutId,
      start: addisTime(1, '10:00'),
      status: 'COMPLETED',
      customerId: sara.id,
    });
    const second = await insertBooking(t, {
      businessId: p.business.id,
      serviceId: p.haircutId,
      start: addisTime(8, '09:00'),
      status: 'IN_PROGRESS',
      customerId: sara.id,
    });
    expect((await req('GET', `/me/loyalty/${p.business.id}`, token)).json()).toEqual({
      loyalty: { every: 2, reward: 'a free haircut', progress: 1, due: false },
    });
    await req('PATCH', `/providers/me/bookings/${second.id}`, p.token, { status: 'COMPLETED' });
    const notes = await notesOf(sara.id);
    expect(notes.find((n) => n.type === 'LOYALTY_REWARD')?.body).toContain('a free haircut');

    const phone = encodeURIComponent(sara.phone);
    const detail = await req('GET', `/providers/me/customers/${phone}`, p.token);
    expect(detail.json()).toMatchObject({ loyalty: { progress: 2, due: true } });
    const given = await req('POST', `/providers/me/customers/${phone}/reward`, p.token);
    expect(given.json()).toMatchObject({ progress: 0, due: false });
    const again = await req('POST', `/providers/me/customers/${phone}/reward`, p.token);
    expect(again.json<{ code: string }>().code).toBe('LOYALTY_NOT_DUE');

    const page = await req('GET', `/providers/${p.business.id}`);
    expect(page.json()).toMatchObject({ loyalty: { every: 2, reward: 'a free haircut' } });
  });
});

describe('offers', () => {
  test('a business posts up to three; they show on its page and on Home until they end', async () => {
    const p = await providerWithServices(t);
    const add = (title: string, days = 7) =>
      req('POST', '/providers/me/offers', p.token, { title, details: 'Weekdays only', days });
    await add('20% off fades');
    await add('Free beard trim', 1);
    const third = await add('Student price');
    expect(third.json<{ offers: unknown[] }>().offers).toHaveLength(3);
    expect((await add('One more')).json<{ code: string }>().code).toBe('TOO_MANY_OFFERS');

    const page = await req('GET', `/providers/${p.business.id}`);
    expect(page.json<{ offers: unknown[] }>().offers).toHaveLength(3);
    const home = await req('GET', '/offers');
    expect(home.json()).toMatchObject({
      offers: expect.arrayContaining([
        expect.objectContaining({ title: '20% off fades', businessId: p.business.id }),
      ]),
    });

    // Two days later the one-day offer has ended.
    t.clock.advance(2 * 86_400_000);
    expect((await req('GET', '/offers')).json<{ offers: unknown[] }>().offers).toHaveLength(2);

    const [first] = (await req('GET', '/providers/me/offers', p.token)).json<{
      offers: { id: string }[];
    }>().offers;
    const removed = await req('DELETE', `/providers/me/offers/${first?.id ?? ''}`, p.token);
    expect(removed.json<{ offers: unknown[] }>().offers).toHaveLength(1);
  });
});

describe('come-back reminders', () => {
  test('one reminder, after the chosen weeks, only if nothing is booked since', async () => {
    const p = await providerWithServices(t);
    await req('PATCH', '/providers/me', p.token, { comeBackWeeks: 3 });
    const sara = await createUser(t, { role: 'CUSTOMER', name: 'Sara' });
    const abel = await createUser(t, { role: 'CUSTOMER', name: 'Abel' });
    const visit = (customerId: string, start: Date, status = 'COMPLETED') =>
      insertBooking(t, {
        businessId: p.business.id,
        serviceId: p.haircutId,
        start,
        status,
        customerId,
      } as never);
    await visit(sara.id, addisTime(1, '10:00'));
    await visit(abel.id, addisTime(1, '11:00'));
    await visit(abel.id, addisTime(20, '11:00'), 'CONFIRMED');

    const at = (days: number) => new Date(addisTime(1, '10:00').getTime() + days * 86_400_000);
    expect(await sendComeBackReminders({ db: t.db }, at(20))).toBe(0);
    await sendComeBackReminders({ db: t.db }, at(22));
    await sendComeBackReminders({ db: t.db }, at(23));
    const saraNotes = (await notesOf(sara.id)).filter((n) => n.type === 'COME_BACK');
    expect(saraNotes).toHaveLength(1);
    // Abel already has his next visit booked.
    expect((await notesOf(abel.id)).filter((n) => n.type === 'COME_BACK')).toHaveLength(0);
  });

  test('nothing is sent while a business has reminders off', async () => {
    const p = await providerWithServices(t);
    const sara = await createUser(t, { role: 'CUSTOMER', name: 'Sara' });
    await insertBooking(t, {
      businessId: p.business.id,
      serviceId: p.haircutId,
      start: addisTime(1, '10:00'),
      status: 'COMPLETED',
      customerId: sara.id,
    });
    const later = new Date(addisTime(1, '10:00').getTime() + 60 * 86_400_000);
    expect(await sendComeBackReminders({ db: t.db }, later)).toBe(0);
  });
});
