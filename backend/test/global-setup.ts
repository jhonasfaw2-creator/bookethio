import { PostgreSqlContainer, type StartedPostgreSqlContainer } from '@testcontainers/postgresql';
import { runMigrations } from '../src/db/migrate.js';

let container: StartedPostgreSqlContainer | undefined;

/** Starts one real PostgreSQL 18 for the whole test run and applies migrations. */
export async function setup(): Promise<void> {
  container = await new PostgreSqlContainer('postgres:18-alpine').start();
  const url = container.getConnectionUri();
  process.env.DATABASE_URL = url;
  await runMigrations(url);
}

export async function teardown(): Promise<void> {
  await container?.stop();
}
