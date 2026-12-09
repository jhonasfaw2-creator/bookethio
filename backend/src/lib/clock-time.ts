const HHMM = /^(\d{2}):(\d{2})$/;

/** "08:30" → 510. "24:00" is allowed as end of day. Anything else is null. */
export function hhmmToMinutes(value: string): number | null {
  const match = HHMM.exec(value);
  if (!match) return null;
  const hours = Number(match[1]);
  const minutes = Number(match[2]);
  if (minutes > 59 || hours > 24 || (hours === 24 && minutes !== 0)) return null;
  return hours * 60 + minutes;
}

/** 510 → "08:30". */
export function minutesToHhmm(total: number): string {
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${pad(Math.floor(total / 60))}:${pad(total % 60)}`;
}

/** Today's date ("YYYY-MM-DD") in Addis Ababa. */
export function addisToday(now: Date): string {
  return new Intl.DateTimeFormat('en-CA', { timeZone: 'Africa/Addis_Ababa' }).format(now);
}

/** Addis Ababa is UTC+3 all year (no daylight saving). */
const ADDIS_OFFSET_MS = 3 * 60 * 60 * 1000;
const DAY_MS = 24 * 60 * 60 * 1000;

/** The UTC instant at which an Addis date ("YYYY-MM-DD") begins. */
export function addisDayStart(date: string): Date {
  return new Date(Date.parse(`${date}T00:00:00Z`) - ADDIS_OFFSET_MS);
}

/** "2026-12-31" + 1 → "2027-01-01". */
export function addDays(date: string, n: number): string {
  return new Date(Date.parse(`${date}T00:00:00Z`) + n * DAY_MS).toISOString().slice(0, 10);
}

/** Weekday of a calendar date, 0 = Sunday … 6 = Saturday. */
export function addisWeekday(date: string): number {
  return new Date(`${date}T00:00:00Z`).getUTCDay();
}

const humanFormat = new Intl.DateTimeFormat('en-US', {
  timeZone: 'Africa/Addis_Ababa',
  weekday: 'short',
  month: 'short',
  day: 'numeric',
  hour: 'numeric',
  minute: '2-digit',
});

/** "Wed, Dec 9, 3:30 PM" in Addis time, for notification text. */
export function formatAddisDateTime(d: Date): string {
  return humanFormat.format(d).replace(/\s/g, ' ');
}
