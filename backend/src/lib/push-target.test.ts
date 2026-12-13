import { describe, expect, test } from 'vitest';
import { pushTarget } from './push.js';

describe('pushTarget', () => {
  test('an installation ID is sent as fid', () => {
    expect(pushTarget('cA60yjhmg1g-aaaaaaa_aa')).toEqual({ fid: 'cA60yjhmg1g-aaaaaaa_aa' });
  });
  test('a registration token is sent as token', () => {
    const t = `cA60yjhmg1gaaaaaaaaaaa:APA91b${'x'.repeat(130)}`;
    expect(pushTarget(t)).toEqual({ token: t });
  });
});
