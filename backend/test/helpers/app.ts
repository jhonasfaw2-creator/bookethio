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
  /** Back to the start time. Call in beforeEach when a test moves the clock. */
  reset: () => void;
}

export const TEST_START = new Date('2026-12-08T09:00:00Z');

export function createTestClock(start: Date = TEST_START): TestClock {
  let current = start.getTime();
  return {
    now: () => new Date(current),
    advance: (ms) => {
      current += ms;
    },
    reset: () => {
      current = start.getTime();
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

/** This worker's own database (see test/global-setup.ts). */
export function workerDatabaseUrl(): string {
  const base = process.env.DATABASE_URL ?? testConfig.databaseUrl;
  const worker = process.env.VITEST_POOL_ID ?? '1';
  return base.replace(/\/[^/]+$/, `/test_w${worker}`);
}

/** Builds the app against the test database. Call `close()` in afterEach/afterAll. */
export async function buildTestApp(overrides: Partial<AppDeps> = {}): Promise<TestApp> {
  const config = { ...testConfig, databaseUrl: workerDatabaseUrl() };
  const db = overrides.db ?? createDb(config.databaseUrl, { max: 4 });
  const sms = new MockSmsSender();
  const clock = createTestClock();
  // High default limits so a test file's many requests from one IP aren't throttled;
  // the limits themselves have their own tests.
  const app = await buildApp({
    config,
    sms,
    now: clock.now,
    rateLimitMax: 10_000,
    otpRateLimitMax: 10_000,
    ...overrides,
    db,
  });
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
