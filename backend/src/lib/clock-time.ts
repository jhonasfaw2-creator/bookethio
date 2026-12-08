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
