import { sql } from 'drizzle-orm';
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { adminAuditLog } from '../../db/schema.js';
import { buildTestApp, type TestApp } from '../../../test/helpers/app.js';
import { resetDb } from '../../../test/helpers/db.js';
import { createUser } from '../../../test/helpers/users.js';
import { recentActivity, recordAudit } from './audit.js';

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

describe('admin audit log', () => {
  test('records an action and lists the newest first with the admin name', async () => {
    const admin = await createUser(t, { role: 'ADMIN', name: 'Hana Admin' });
    const at = t.clock.now();
    await recordAudit(
      t.db,
      { adminId: admin.id, action: 'USER_SUSPENDED', entityType: 'USER', entityId: 'u-1' },
      at,
    );
    await recordAudit(
      t.db,
      {
        adminId: admin.id,
        action: 'BUSINESS_STATUS_CHANGED',
        entityType: 'BUSINESS',
        entityId: 'b-1',
        details: { from: 'PENDING', to: 'APPROVED' },
      },
      new Date(at.getTime() + 1000),
    );

    const [row] = await t.db.select().from(adminAuditLog).limit(1);
    expect(row).toMatchObject({ adminId: admin.id, entityType: 'USER', entityId: 'u-1' });

    const items = await recentActivity(t.db, 10);
    expect(items.map((i) => i.action)).toEqual(['BUSINESS_STATUS_CHANGED', 'USER_SUSPENDED']);
    expect(items[0]).toMatchObject({
      adminName: 'Hana Admin',
      entityType: 'BUSINESS',
      entityId: 'b-1',
      createdAt: new Date(at.getTime() + 1000).toISOString(),
    });
    expect(await recentActivity(t.db, 1)).toHaveLength(1);
  });

  test('cannot be edited or deleted, even directly in the database', async () => {
    const admin = await createUser(t, { role: 'ADMIN', name: 'Hana Admin' });
    await recordAudit(
      t.db,
      { adminId: admin.id, action: 'USER_SUSPENDED', entityType: 'USER', entityId: 'u-1' },
      t.clock.now(),
    );
    const refused = { cause: { message: expect.stringMatching(/append-only/) as unknown } };
    await expect(t.db.execute(sql`update admin_audit_log set action = 'X'`)).rejects.toMatchObject(
      refused,
    );
    await expect(t.db.execute(sql`delete from admin_audit_log`)).rejects.toMatchObject(refused);
    expect(await t.db.select().from(adminAuditLog)).toHaveLength(1);

    await resetDb(t.db);
    expect(await t.db.select().from(adminAuditLog)).toHaveLength(0);
  });
});
