import type { FastifyInstance } from 'fastify';
import { buildApp, type AppDeps } from '../../src/app.js';
import { closeDb, createDb, type Db } from '../../src/db/client.js';
import { MockSmsSender } from '../../src/lib/sms.js';
import { testConfig } from './config.js';

export { testConfig };

/** A clock tests can move forward, so expiry rules are tested without waiting. */
export interface TestClock {
  now: () => Date;
  advance: (ms: number) => void;
}

export const TEST_START = new Date('2026-12-08T09:00:00Z');

export function createTestClock(start: Date = TEST_START): TestClock {
  let current = start.getTime();
  return {
    now: () => new Date(current),
    advance: (ms) => {
      current += ms;
    },
  };
}

export interface TestApp {
  app: FastifyInstance;
  db: Db;
  sms: MockSmsSender;
  clock: TestClock;
  close(): Promise<void>;
}

/** Builds the app against the test database. Call `close()` in afterEach/afterAll. */
export async function buildTestApp(overrides: Partial<AppDeps> = {}): Promise<TestApp> {
  const config = { ...testConfig, databaseUrl: process.env.DATABASE_URL ?? testConfig.databaseUrl };
  const db = overrides.db ?? createDb(config.databaseUrl, { max: 4 });
  const sms = new MockSmsSender();
  const clock = createTestClock();
  const app = await buildApp({ config, sms, now: clock.now, ...overrides, db });
  return {
    app,
    db,
    sms,
    clock,
    async close() {
      await app.close();
      await closeDb(db);
    },
  };
}
