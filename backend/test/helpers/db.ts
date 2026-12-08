import { sql } from 'drizzle-orm';
import type { Db } from '../../src/db/client.js';

/** Empties every app table. Call in beforeEach so tests don't see each other's rows. */
export async function resetDb(db: Db): Promise<void> {
  const rows = await db.execute<{ tablename: string }>(
    sql`select tablename from pg_tables where schemaname = 'public' and tablename not like '__drizzle%'`,
  );
  const tables = rows.map((r) => `"${r.tablename}"`).join(', ');
  if (tables) await db.execute(sql.raw(`truncate ${tables} restart identity cascade`));
}
