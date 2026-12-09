import { addisDayStart } from '../../lib/clock-time.js';

/** Candidate start times are this far apart. */
export const SLOT_STEP_MINS = 30;
/** A slot must start at least this long from now. */
export const MIN_NOTICE_MINS = 60;

const MINUTE_MS = 60_000;

/** One weekday's opening hours, in minutes since midnight (Addis time). */
export interface DayHours {
  openMin: number;
  closeMin: number;
  breakStartMin: number | null;
  breakEndMin: number | null;
}

export interface TimeRange {
  start: Date;
  end: Date;
}

export interface DaySlotsInput {
  /** Addis date, "YYYY-MM-DD". */
  date: string;
  /** Null when the business doesn't open that weekday. */
  hours: DayHours | null;
  isDayOff: boolean;
  durationMins: number;
  /** Times already held by active bookings. */
  busy: TimeRange[];
  now: Date;
}

export interface DaySlots {
  isOpen: boolean;
  slots: { start: Date; available: boolean }[];
}

/**
 * The bookable start times of one day for a service of the given length (spec §8.2). Pure: the
 * caller loads hours, days off and bookings.
 */
export function daySlots(input: DaySlotsInput): DaySlots {
  const { hours } = input;
  if (!hours || input.isDayOff) return { isOpen: false, slots: [] };

  const dayStart = addisDayStart(input.date).getTime();
  const earliest = input.now.getTime() + MIN_NOTICE_MINS * MINUTE_MS;
  const slots: DaySlots['slots'] = [];

  for (let m = hours.openMin; m + input.durationMins <= hours.closeMin; m += SLOT_STEP_MINS) {
    const end = m + input.durationMins;
    if (
      hours.breakStartMin !== null &&
      hours.breakEndMin !== null &&
      m < hours.breakEndMin &&
      end > hours.breakStartMin
    ) {
      continue;
    }
    const start = dayStart + m * MINUTE_MS;
    const finish = dayStart + end * MINUTE_MS;
    const taken = input.busy.some((b) => b.start.getTime() < finish && b.end.getTime() > start);
    slots.push({ start: new Date(start), available: start >= earliest && !taken });
  }
  return { isOpen: true, slots };
}
