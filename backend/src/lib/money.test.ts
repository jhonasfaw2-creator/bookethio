import { expect, test } from 'vitest';
import { etbToSantim, santimToEtb } from './money.js';

test('ETB converts to whole santim without float drift', () => {
  expect(etbToSantim(150.5)).toBe(15050);
  expect(etbToSantim(0.1 + 0.2)).toBe(30);
  expect(etbToSantim(0)).toBe(0);
  expect(etbToSantim(1_000_000)).toBe(100_000_000);
});

test('santim converts back to the same ETB number', () => {
  expect(santimToEtb(15050)).toBe(150.5);
  expect(santimToEtb(30)).toBe(0.3);
  expect(santimToEtb(etbToSantim(0.1 + 0.2))).toBe(0.3);
});
