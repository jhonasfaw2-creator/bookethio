import type { LoggerOptions } from 'pino';
import type { Config } from '../config.js';

/** Fields that must never reach the logs: tokens, OTP codes, phone numbers. */
const REDACT_PATHS = [
  'req.headers.authorization',
  '*.authorization',
  '*.accessToken',
  '*.refreshToken',
  '*.code',
  '*.otp',
  '*.phone',
];

export function loggerOptions(config: Config): LoggerOptions {
  return {
    level: config.logLevel,
    redact: { paths: REDACT_PATHS, censor: '[REDACTED]' },
    // Pretty logs only for a developer at a terminal; containers and CI get JSON.
    ...(config.nodeEnv === 'development' && process.stdout.isTTY
      ? { transport: { target: 'pino-pretty', options: { translateTime: 'HH:MM:ss' } } }
      : {}),
  };
}

/** '+251911223344' → '+2519*****344'. Safe to log. */
export function maskPhone(phone: string): string {
  if (phone.length <= 8) return '*'.repeat(phone.length);
  return phone.slice(0, 5) + '*'.repeat(phone.length - 8) + phone.slice(-3);
}
