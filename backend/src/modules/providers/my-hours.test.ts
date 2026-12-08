import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { z } from 'zod';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { resetDb } from '../../../test/helpers/db.js';
import { createBusiness } from '../../../test/helpers/providers.js';
import { bearer, createUser, tokenFor } from '../../../test/helpers/users.js';

/** What provider_business_sheets.dart reads back. */
const availabilityContract = z.object({
  workingHours: z.array(
    z.object({
      dayOfWeek: z.number().int(),
      openTime: z.string(),
      closeTime: z.string(),
      breakStart: z.string().nullable(),
      breakEnd: z.string().nullable(),
    }),
  ),
  daysOff: z.array(z.object({ date: z.string(), reason: z.string().nullable() })),
});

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

const url = '/providers/me/availability';
const get = async (token: string) => {
  const res = await t.app.inject({ method: 'GET', url, headers: bearer(token) });
  expect(res.statusCode).toBe(200);
  return availabilityContract.parse(res.json());
};
const put = (token: string, payload: Record<string, unknown>) =>
  t.app.inject({ method: 'PUT', url, headers: bearer(token), payload });

// What the hours sheet sends when the lunch break is switched off.
const weekday = (dayOfWeek: number) => ({
  dayOfWeek,
  openTime: '08:30',
  closeTime: '19:00',
  breakStart: null,
  breakEnd: null,
});

describe('provider hours and days off', () => {
  test('onboarding hours come back as the app sent them', async () => {
    const { token } = await createBusiness(t);
    const body = await get(token);
    expect(body.workingHours.map((d) => d.dayOfWeek)).toEqual([1, 2, 3, 4, 5, 6]);
    expect(body.workingHours[0]).toEqual({
      dayOfWeek: 1,
      openTime: '08:00',
      closeTime: '20:00',
      breakStart: '13:00',
      breakEnd: '14:00',
    });
    expect(body.daysOff).toEqual([]);
  });

  test('saving replaces the whole week and the days off', async () => {
    const { token } = await createBusiness(t);
    const res = await put(token, {
      workingHours: [5, 1, 2, 3, 4].map(weekday),
      daysOff: [
        { date: '2026-12-25', reason: 'Holiday' },
        { date: '2026-12-20' },
        { date: '2026-12-20' },
      ],
    });
    expect(res.statusCode).toBe(200);
    const body = await get(token);
    expect(availabilityContract.parse(res.json())).toEqual(body);
    expect(body.workingHours.map((d) => d.dayOfWeek)).toEqual([1, 2, 3, 4, 5]);
    expect(body.workingHours[0]).toMatchObject({
      openTime: '08:30',
      breakStart: null,
      breakEnd: null,
    });
    expect(body.daysOff).toEqual([
      { date: '2026-12-20', reason: null },
      { date: '2026-12-25', reason: 'Holiday' },
    ]);
  });

  test('an empty week means closed every day', async () => {
    const { token } = await createBusiness(t);
    expect((await put(token, { workingHours: [], daysOff: [] })).statusCode).toBe(200);
    expect((await get(token)).workingHours).toEqual([]);
  });

  test('days off in the past are not shown', async () => {
    const { token } = await createBusiness(t);
    // The test clock is 2026-12-08 12:00 in Addis Ababa.
    await put(token, {
      workingHours: [],
      daysOff: [{ date: '2026-12-07' }, { date: '2026-12-08' }, { date: '2026-12-09' }],
    });
    expect((await get(token)).daysOff.map((d) => d.date)).toEqual(['2026-12-08', '2026-12-09']);
  });

  test.each([
    ['a repeated day', { workingHours: [weekday(1), weekday(1)] }, 'workingHours.1.dayOfWeek'],
    [
      'closing before opening',
      { workingHours: [{ ...weekday(1), openTime: '19:00', closeTime: '08:00' }] },
      'workingHours.0.closeTime',
    ],
    [
      'a break outside hours',
      { workingHours: [{ ...weekday(1), breakStart: '06:00', breakEnd: '07:00' }] },
      'workingHours.0.breakStart',
    ],
    ['a made-up date', { daysOff: [{ date: '2026-02-30' }] }, 'daysOff.0.date'],
    ['day 7', { workingHours: [weekday(7)] }, 'workingHours.0.dayOfWeek'],
  ])('%s is a 400 naming the field, and nothing changes', async (_name, override, field) => {
    const { token } = await createBusiness(t);
    const res = await put(token, { workingHours: [], daysOff: [], ...override });
    expect(res.statusCode).toBe(400);
    expect(res.json<{ details: Record<string, string> }>().details).toHaveProperty([field]);
    expect((await get(token)).workingHours).toHaveLength(6);
  });

  test('text a provider types is only ever sent back as JSON, never as a web page', async () => {
    const { token } = await createBusiness(t);
    const reason = '<script>alert(1)</script>';
    const res = await put(token, { workingHours: [], daysOff: [{ date: '2026-12-25', reason }] });
    expect(res.statusCode).toBe(200);
    expect(res.headers['content-type']).toMatch(/^application\/json/);
    expect(res.headers['x-content-type-options']).toBe('nosniff');
    expect(availabilityContract.parse(res.json()).daysOff[0]?.reason).toBe(reason);
  });

  test('a provider without a business is told to set one up', async () => {
    const owner = await createUser(t, { role: 'PROVIDER' });
    const token = await tokenFor(t, owner);
    const res = await t.app.inject({ method: 'GET', url, headers: bearer(token) });
    expect(res.statusCode).toBe(404);
    expect(res.json()).toMatchObject({ code: 'BUSINESS_NOT_FOUND' });
    expect((await put(token, { workingHours: [], daysOff: [] })).statusCode).toBe(404);
  });
});
