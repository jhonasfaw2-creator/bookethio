import { availableParallelism } from 'node:os';
import { PostgreSqlContainer, type StartedPostgreSqlContainer } from '@testcontainers/postgresql';
import postgres from 'postgres';
import { runMigrations } from '../src/db/migrate.js';

let container: StartedPostgreSqlContainer | undefined;

/** Enough databases for every parallel test worker (VITEST_POOL_ID is 1-based). */
export const WORKER_DATABASES = availableParallelism() + 1;

/**
 * Starts one real PostgreSQL 18, migrates a template database, then copies it once per test
 * worker. Test files run in parallel, and each worker gets its own database, so one file's
 * cleanup can never wipe another file's data.
 */
export async function setup(): Promise<void> {
  container = await new PostgreSqlContainer('postgres:18-alpine').start();
  const templateUrl = container.getConnectionUri();
  await runMigrations(templateUrl);

  const admin = postgres(templateUrl.replace(/\/[^/]+$/, '/postgres'), {
    max: 1,
    onnotice: () => undefined,
  });
  const template = container.getDatabase();
  for (let i = 1; i <= WORKER_DATABASES; i++) {
    await admin.unsafe(`create database "test_w${String(i)}" template "${template}"`);
  }
  await admin.end();

  process.env.DATABASE_URL = templateUrl;
}

export async function teardown(): Promise<void> {
  await container?.stop();
}
