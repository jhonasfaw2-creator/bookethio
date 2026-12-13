import { randomBytes } from 'node:crypto';
import { mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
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
  sms: undefined,
  storeReview: undefined,
  trustProxy: 0,
  logLevel: 'silent',
  corsOrigins: [],
  sentryDsn: undefined,
  uploadDir: mkdtempSync(join(tmpdir(), 'bookethio-uploads-')),
  fcmServiceAccount: undefined,
  androidApp: { packageName: 'com.example.ethio_booking', certFingerprints: [] },
  payments: {
    mock: false,
    publicBaseUrl: 'http://bookethio.test',
    platformFeePercent: 10,
    holdMinutes: 15,
    chapa: undefined,
  },
};
