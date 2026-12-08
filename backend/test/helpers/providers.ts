import { eq } from 'drizzle-orm';
import { businesses, type BusinessStatus, type User } from '../../src/db/schema.js';
import { myBusinessContract, type MyBusinessContract } from '../contract/providers.contract.js';
import type { TestApp } from './app.js';
import { bearer, createUser, tokenFor } from './users.js';

/** What the app's onboarding screen sends (provider_onboarding_screen.dart). */
export function onboardingBody(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  const day = (dayOfWeek: number) => ({
    dayOfWeek,
    openTime: '08:00',
    closeTime: '20:00',
    breakStart: '13:00',
    breakEnd: '14:00',
  });
  return {
    businessName: 'Abebe Barber',
    categoryId: 'barber',
    phone: '+251911223344',
    location: 'Bole, Addis Ababa',
    gallery: [],
    openTime: 8,
    closeTime: 20,
    services: [
      { name: 'Haircut', durationMins: 30, priceETB: 150 },
      { name: 'Skin Fade', durationMins: 45, priceETB: 250 },
    ],
    workingHours: [1, 2, 3, 4, 5, 6].map(day),
    daysOff: [],
    ...overrides,
  };
}

export interface TestBusiness {
  owner: User;
  token: string;
  business: MyBusinessContract;
}

/** A PROVIDER user with a business created through the API. */
export async function createBusiness(
  t: TestApp,
  overrides: Record<string, unknown> = {},
  opts: { status?: BusinessStatus } = {},
): Promise<TestBusiness> {
  const owner = await createUser(t, { role: 'PROVIDER', name: 'Owner' });
  const token = await tokenFor(t, owner);
  const res = await t.app.inject({
    method: 'POST',
    url: '/providers/me',
    headers: bearer(token),
    payload: onboardingBody(overrides),
  });
  if (res.statusCode !== 201)
    throw new Error(`createBusiness: ${String(res.statusCode)} ${res.body}`);
  const business = myBusinessContract.parse(res.json());
  if (opts.status) {
    await t.db
      .update(businesses)
      .set({ status: opts.status })
      .where(eq(businesses.id, business.id));
  }
  return { owner, token, business };
}
