import { afterAll, beforeAll, beforeEach, expect, test } from 'vitest';
import { idempotencyKeys } from '../db/schema.js';
import { buildTestApp, type TestApp } from '../../test/helpers/app.js';
import { resetDb } from '../../test/helpers/db.js';
import { createUser } from '../../test/helpers/users.js';
import { runPrune } from './prune-idempotency.js';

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

test('removes expired keys and reports only how many', async () => {
  const user = await createUser(t, { role: 'CUSTOMER' });
  const now = new Date('2026-12-10T09:00:00Z');
  await t.db.insert(idempotencyKeys).values([
    { userId: user.id, key: 'old', requestHash: 'h', createdAt: new Date('2026-12-08T09:00:00Z') },
    {
      userId: user.id,
      key: 'fresh',
      requestHash: 'h',
      createdAt: new Date('2026-12-10T08:00:00Z'),
    },
  ]);
  const lines: string[] = [];
  expect(await runPrune(t.db, now, (line) => lines.push(line))).toBe(1);
  expect(lines).toEqual(['Expired request keys removed: 1']);
  expect((await t.db.select().from(idempotencyKeys)).map((r) => r.key)).toEqual(['fresh']);
});
