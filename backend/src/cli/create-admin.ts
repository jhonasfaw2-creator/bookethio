import { parseArgs } from 'node:util';
import { pathToFileURL } from 'node:url';
import { getTableColumns, sql } from 'drizzle-orm';
import { closeDb, createDb, type Db } from '../db/client.js';
import { users, type User } from '../db/schema.js';
import { badRequest } from '../lib/errors.js';
import { maskPhone } from '../lib/logger.js';
import { normalizeEthiopianPhone } from '../lib/phone.js';

/**
 * The only way to make an admin: run on the server, never through the API.
 * Creates the user, or promotes an existing one and invalidates their old tokens.
 */
export async function createAdmin(
  db: Db,
  input: { phone: string; name: string },
): Promise<{ user: User; created: boolean }> {
  const phone = normalizeEthiopianPhone(input.phone);
  const name = input.name.trim();
  if (!phone)
    throw badRequest('VALIDATION_ERROR', 'Invalid phone', {
      phone: 'Not an Ethiopian mobile number',
    });
  if (name.length < 2 || name.length > 60) {
    throw badRequest('VALIDATION_ERROR', 'Invalid name', { name: 'Must be 2 to 60 characters' });
  }

  const [row] = await db
    .insert(users)
    .values({ phone, name, role: 'ADMIN' })
    .onConflictDoUpdate({
      target: users.phone,
      set: {
        role: 'ADMIN',
        name,
        tokenVersion: sql`${users.tokenVersion} + 1`,
        updatedAt: new Date(),
      },
    })
    .returning({ ...getTableColumns(users), created: sql<boolean>`(xmax = 0)` });
  if (!row) throw new Error('admin upsert failed');
  const { created, ...user } = row;
  return { user, created };
}

// pnpm admin:create --phone 0911223344 --name "Your Name"
const invokedDirectly = process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href;
if (invokedDirectly) {
  const { values } = parseArgs({
    options: { phone: { type: 'string' }, name: { type: 'string' } },
  });
  const url = process.env.DATABASE_URL;
  if (!values.phone || !values.name || !url) {
    console.error('Usage: DATABASE_URL=… pnpm admin:create --phone 0911223344 --name "Your Name"');
    process.exit(1);
  }
  const db = createDb(url, { max: 1 });
  createAdmin(db, { phone: values.phone, name: values.name })
    .then(({ user, created }) => {
      console.log(`Admin ready: ${maskPhone(user.phone)} (${created ? 'created' : 'promoted'})`);
    })
    .catch((err: unknown) => {
      console.error(err instanceof Error ? err.message : err);
      process.exitCode = 1;
    })
    .finally(() => closeDb(db));
}
