import type { User } from '../../src/db/schema.js';
import type { TestApp } from './app.js';
import { bearer, createUser, tokenFor } from './users.js';

/** An ADMIN user and request headers carrying their token. */
export async function adminUser(
  t: TestApp,
  name = 'Hana Admin',
): Promise<{ user: User; token: string; headers: Record<string, string> }> {
  const user = await createUser(t, { role: 'ADMIN', name });
  const token = await tokenFor(t, user);
  return { user, token, headers: bearer(token) };
}
