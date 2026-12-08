/** Money is stored as whole santim (1 ETB = 100 santim) and sent to the app as ETB. */
export const etbToSantim = (etb: number): number => Math.round(etb * 100);

export const santimToEtb = (santim: number): number => santim / 100;
