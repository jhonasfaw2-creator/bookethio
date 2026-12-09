import { describe, expect, test } from 'vitest';
import { nowFrom } from './now.js';
import { single } from './rows.js';

describe('single', () => {
  test('returns the first row, or throws the given error when there is none', () => {
    expect(single([1, 2], new Error('none'))).toBe(1);
    expect(() => single([], new Error('none'))).toThrow('none');
  });
});

describe('nowFrom', () => {
  test('uses the injected clock when there is one, else the real time', () => {
    const fixed = new Date('2026-12-08T09:00:00Z');
    expect(nowFrom({ now: () => fixed })).toBe(fixed);
    const before = Date.now();
    expect(nowFrom({}).getTime()).toBeGreaterThanOrEqual(before);
  });
});
