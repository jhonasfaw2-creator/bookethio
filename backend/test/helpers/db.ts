import { readFileSync } from 'node:fs';
import { sql } from 'drizzle-orm';
import type { Db } from '../../src/db/client.js';

const categorySeed = readFileSync(
  new URL('../../drizzle/0003_seed_categories.sql', import.meta.url),
  'utf8',
);

/**
 * Empties every app table, then puts back the seeded categories (they come from a migration,
 * so a fresh database always has them). Call in beforeEach so tests don't see each other's rows.
 */
export async function resetDb(db: Db): Promise<void> {
  const rows = await db.execute<{ tablename: string }>(
    sql`select tablename from pg_tables where schemaname = 'public' and tablename not like '__drizzle%'`,
  );
  const tables = rows.map((r) => `"${r.tablename}"`).join(', ');
  if (tables) await db.execute(sql.raw(`truncate ${tables} restart identity cascade`));
  await db.execute(sql.raw(categorySeed));
}
