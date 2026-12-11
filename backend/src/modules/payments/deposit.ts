import type { DepositType } from '../../db/schema.js';

/** BOTA's floor on a deposit: 10% of the price and at least ETB 50 (decision 24). */
export const MIN_DEPOSIT_PERCENT = 10;
export const MIN_DEPOSIT_SANTIM = 50_00;

/** Every deposit is a whole birr: easier to read, and telebirr takes birr with two decimals. */
const BIRR = 100;

const roundUpToBirr = (santim: number) => Math.ceil(santim / BIRR) * BIRR;

/**
 * What a customer pays upfront for a service at `priceSantim`, under the business's setting.
 * Never below BOTA's floor, never above the price. A free service has no deposit.
 */
export function depositFor(
  priceSantim: number,
  setting: { depositType: DepositType; depositValue: number },
): number {
  if (priceSantim <= 0) return 0;
  const asked =
    setting.depositType === 'FULL'
      ? priceSantim
      : setting.depositType === 'FIXED'
        ? setting.depositValue
        : (priceSantim * setting.depositValue) / 100;
  const floor = Math.max((priceSantim * MIN_DEPOSIT_PERCENT) / 100, MIN_DEPOSIT_SANTIM);
  return Math.min(priceSantim, roundUpToBirr(Math.max(asked, floor)));
}

/** BOTA's share of a deposit, in whole santim, rounded down so the business never loses a cent. */
export function platformFeeFor(depositSantim: number, feePercent: number): number {
  return Math.floor((depositSantim * feePercent) / 100);
}

/**
 * True while a customer may still cancel with their deposit back (or move once): before
 * `windowHours` hours ahead of the start (decision 24).
 */
export function isBeforeCancelWindow(startsAt: Date, windowHours: number, now: Date): boolean {
  return now.getTime() < startsAt.getTime() - windowHours * 3_600_000;
}
