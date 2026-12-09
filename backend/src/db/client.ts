import { sql } from 'drizzle-orm';
import { drizzle, type PostgresJsDatabase } from 'drizzle-orm/postgres-js';
import postgres from 'postgres';
import * as schema from './schema.js';

export type Db = PostgresJsDatabase<typeof schema> & { $client: postgres.Sql };

/** A transaction on the database. */
export type Tx = Parameters<Parameters<Db['transaction']>[0]>[0];

/** The database, or a transaction on it. */
export type Executor = Db | Tx;

export interface DbOptions {
  /** Pool size. Default 10. */
  max?: number;
  /** Seconds to wait for a connection. Default 2. */
  connectTimeoutSec?: number;
}

export function createDb(databaseUrl: string, opts: DbOptions = {}): Db {
  const client = postgres(databaseUrl, {
    max: opts.max ?? 10,
    connect_timeout: opts.connectTimeoutSec ?? 2,
    onnotice: () => undefined,
  });
  return drizzle({ client, schema });
}

/** True when the database answers `select 1` within `timeoutMs`. Never throws. */
export async function pingDb(db: Db, timeoutMs = 2000): Promise<boolean> {
  let timer: NodeJS.Timeout | undefined;
  const timeout = new Promise<false>((resolve) => {
    timer = setTimeout(() => {
      resolve(false);
    }, timeoutMs);
  });
  const ping = db
    .execute(sql`select 1`)
    .then(() => true)
    .catch(() => false);
  try {
    return await Promise.race([ping, timeout]);
  } finally {
    clearTimeout(timer);
  }
}

export async function closeDb(db: Db): Promise<void> {
  await db.$client.end({ timeout: 5 });
}
