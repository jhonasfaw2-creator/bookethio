import { randomBytes } from 'node:crypto';
import type { Config } from '../../src/config.js';

/** Config used by tests. databaseUrl comes from the Testcontainers global setup. */
export const testConfig: Config = {
  nodeEnv: 'test',
  port: 0,
  host: '127.0.0.1',
  databaseUrl: process.env.DATABASE_URL ?? 'postgres://test:test@127.0.0.1:5432/test',
  jwtSecret: randomBytes(32).toString('hex'), // generated per run: no secret-like text in git
  accessTokenTtl: '30d',
  refreshTokenTtl: '60d',
  smsProvider: 'mock',
  logLevel: 'silent',
  corsOrigins: [],
  sentryDsn: undefined,
};
