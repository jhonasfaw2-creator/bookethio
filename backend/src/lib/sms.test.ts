import { expect, test } from 'vitest';
import { MockSmsSender } from './sms.js';

test('mock sender logs the masked phone and the code, and remembers the code', async () => {
  const lines: string[] = [];
  const sms = new MockSmsSender((msg) => lines.push(msg));
  await sms.sendOtp('+251911223344', '123456');
  expect(sms.kind).toBe('mock');
  expect(lines).toHaveLength(1);
  expect(lines[0]).toContain('+2519*****344');
  expect(lines[0]).toContain('123456');
  expect(lines[0]).not.toContain('+251911223344');
  expect(sms.lastCodeFor('+251911223344')).toBe('123456');
  expect(sms.lastCodeFor('+251900000000')).toBeUndefined();
});
