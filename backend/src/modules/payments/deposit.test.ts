import { describe, expect, it } from 'vitest';
import { depositFor, isBeforeCancelWindow, platformFeeFor } from './deposit.js';

const ETB = (n: number) => n * 100;

describe('depositFor', () => {
  it('takes the business percentage of the price', () => {
    expect(depositFor(ETB(1000), { depositType: 'PERCENT', depositValue: 20 })).toBe(ETB(200));
  });

  it('never goes below ETB 50', () => {
    expect(depositFor(ETB(300), { depositType: 'PERCENT', depositValue: 10 })).toBe(ETB(50));
  });

  it('never goes below 10% of the price, even with a small fixed amount', () => {
    expect(depositFor(ETB(2000), { depositType: 'FIXED', depositValue: ETB(60) })).toBe(ETB(200));
  });

  it('uses a fixed amount above the floor as is', () => {
    expect(depositFor(ETB(1000), { depositType: 'FIXED', depositValue: ETB(150) })).toBe(ETB(150));
  });

  it('is the whole price when the business asks for it', () => {
    expect(depositFor(ETB(750), { depositType: 'FULL', depositValue: 0 })).toBe(ETB(750));
  });

  it('is never more than the price', () => {
    expect(depositFor(ETB(30), { depositType: 'PERCENT', depositValue: 10 })).toBe(ETB(30));
    expect(depositFor(ETB(100), { depositType: 'FIXED', depositValue: ETB(500) })).toBe(ETB(100));
  });

  it('rounds up to a whole birr', () => {
    expect(depositFor(ETB(999), { depositType: 'PERCENT', depositValue: 15 })).toBe(ETB(150));
  });

  it('is zero for a free service', () => {
    expect(depositFor(0, { depositType: 'FULL', depositValue: 0 })).toBe(0);
  });
});

describe('platformFeeFor', () => {
  it('is BOTA’s percentage, rounded down to the santim', () => {
    expect(platformFeeFor(ETB(200), 10)).toBe(ETB(20));
    expect(platformFeeFor(5_005, 10)).toBe(500);
  });
});

describe('isBeforeCancelWindow', () => {
  const start = new Date('2026-12-20T10:00:00Z');

  it('is true more than the window ahead of the start', () => {
    expect(isBeforeCancelWindow(start, 24, new Date('2026-12-19T09:59:00Z'))).toBe(true);
  });

  it('is false inside the window', () => {
    expect(isBeforeCancelWindow(start, 24, new Date('2026-12-19T10:00:00Z'))).toBe(false);
  });

  it('with a zero window, is true until the start', () => {
    expect(isBeforeCancelWindow(start, 0, new Date('2026-12-20T09:59:00Z'))).toBe(true);
  });
});
