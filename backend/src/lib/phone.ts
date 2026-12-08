/** Ethiopian mobile numbers in E.164: +2519XXXXXXXX (Ethio Telecom) or +2517XXXXXXXX (Safaricom). */
export const ETHIOPIAN_E164 = /^\+251[79]\d{8}$/;

/**
 * Same rules as the app's `AuthService.normalizeEthiopianPhone`, so `0911223344`,
 * `911223344`, `251911223344` and `+251 91 122 3344` are all one person.
 */
export function normalizeEthiopianPhone(raw: string): string | null {
  const digits = raw.replace(/\D/g, '');
  let local: string | null = null;
  if (digits.length === 9) local = digits;
  else if (digits.length === 10 && digits.startsWith('0')) local = digits.slice(1);
  else if (digits.length === 12 && digits.startsWith('251')) local = digits.slice(3);
  if (local === null || !/^[79]/.test(local)) return null;
  return `+251${local}`;
}
