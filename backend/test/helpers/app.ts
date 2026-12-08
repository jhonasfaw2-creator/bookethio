import type { FastifyInstance } from 'fastify';
import { buildApp, type AppDeps } from '../../src/app.js';
import { closeDb, createDb, type Db } from '../../src/db/client.js';
import { testConfig } from './config.js';

export { testConfig };

export interface TestApp {
  app: FastifyInstance;
  db: Db;
  close(): Promise<void>;
}

/** Builds the app against the test database. Call `close()` in afterEach/afterAll. */
export async function buildTestApp(overrides: Partial<AppDeps> = {}): Promise<TestApp> {
  const config = { ...testConfig, databaseUrl: process.env.DATABASE_URL ?? testConfig.databaseUrl };
  const db = overrides.db ?? createDb(config.databaseUrl, { max: 2 });
  const app = await buildApp({ config, ...overrides, db });
  return {
    app,
    db,
    async close() {
      await app.close();
      await closeDb(db);
    },
  };
}
