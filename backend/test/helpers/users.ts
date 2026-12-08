import { randomUUID } from 'node:crypto';
import { users, type Role, type User } from '../../src/db/schema.js';
import { signAccessToken } from '../../src/lib/auth/jwt.js';
import type { TestApp } from './app.js';
import { testConfig } from './config.js';

let counter = 0;

/** A fresh user with a unique phone. */
export async function createUser(
  t: TestApp,
  values: { role?: Role | null; name?: string; isActive?: boolean } = {},
): Promise<User> {
  counter += 1;
  const phone = `+2519${String(10_000_000 + counter).slice(-8)}`;
  const [user] = await t.db
    .insert(users)
    .values({
      phone,
      role: values.role ?? null,
      name: values.name ?? null,
      isActive: values.isActive ?? true,
    })
    .returning();
  if (!user) throw new Error('createUser failed');
  return user;
}

/** An access token for a user, as the server would sign it. */
export function tokenFor(
  t: TestApp,
  user: User,
  opts: { ttl?: string; scope?: 'full' | 'onboarding'; sessionId?: string } = {},
): Promise<string> {
  return signAccessToken(
    testConfig.jwtSecret,
    opts.ttl ?? '30d',
    {
      userId: user.id,
      role: user.role,
      tokenVersion: user.tokenVersion,
      scope: opts.scope ?? (user.role ? 'full' : 'onboarding'),
      sessionId: opts.sessionId ?? randomUUID(),
    },
    t.clock.now(),
  );
}

export const bearer = (token: string) => ({ authorization: `Bearer ${token}` });
