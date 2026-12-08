import { Writable } from 'node:stream';
import { pino } from 'pino';
import { describe, expect, test } from 'vitest';
import { testConfig } from '../../test/helpers/config.js';
import { loggerOptions, maskPhone } from './logger.js';

describe('maskPhone', () => {
  test('keeps country prefix and last three digits', () => {
    expect(maskPhone('+251911223344')).toBe('+2519*****344');
  });
});

describe('loggerOptions', () => {
  test('redacts tokens, OTP codes and authorization headers', () => {
    let output = '';
    const sink = new Writable({
      write(chunk: Buffer, _enc, done) {
        output += chunk.toString();
        done();
      },
    });
    const options = loggerOptions({ ...testConfig, logLevel: 'info' });
    const logger = pino(options, sink);

    logger.info({
      req: { headers: { authorization: 'Bearer abc' } },
      body: { code: '123456', refreshToken: 'r-secret', phone: '+251911223344' },
    });

    expect(output).not.toContain('Bearer abc');
    expect(output).not.toContain('123456');
    expect(output).not.toContain('r-secret');
    expect(output).not.toContain('+251911223344');
    expect(output).toContain('[REDACTED]');
  });
});
