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

/** A booked time and the chairs (seats) it holds: seat … seat + party - 1, within capacity. */
export interface BusyRange extends TimeRange {
  seat: number;
  /** People in the booking; 1 when left out. */
  party?: number;
}

/** Chairs 1 … `seats` that no busy range overlaps during [start, end). */
export function freeSeats(busy: BusyRange[], seats: number, start: number, end: number): number[] {
  const taken = new Set<number>();
  for (const b of busy) {
    if (b.start.getTime() < end && b.end.getTime() > start) {
      for (let s = b.seat; s < b.seat + (b.party ?? 1); s++) taken.add(s);
    }
  }
  return Array.from({ length: seats }, (_, i) => i + 1).filter((seat) => !taken.has(seat));
}

/**
 * First chairs of every run of `party` free chairs side by side during [start, end), lowest
 * first: where a group can sit together. For one person, the same as `freeSeats`.
 */
export function freeBlocks(
  busy: BusyRange[],
  seats: number,
  start: number,
  end: number,
  party = 1,
): number[] {
  const free = new Set(freeSeats(busy, seats, start, end));
  const out: number[] = [];
  for (let s = 1; s + party - 1 <= seats; s++) {
    let ok = true;
    for (let k = s; k < s + party; k++) if (!free.has(k)) ok = false;
    if (ok) out.push(s);
  }
  return out;
}

export interface DaySlotsInput {
  /** Addis date, "YYYY-MM-DD". */
  date: string;
  /** Null when the business doesn't open that weekday. */
  hours: DayHours | null;
  isDayOff: boolean;
  durationMins: number;
  /** Times already held by active bookings, with their chair. */
  busy: BusyRange[];
  /** How many customers the business serves at once. */
  seats: number;
  /** People booking together; they need that many chairs side by side. */
  party?: number;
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
    const taken = freeBlocks(input.busy, input.seats, start, finish, input.party ?? 1).length === 0;
    slots.push({ start: new Date(start), available: start >= earliest && !taken });
  }
  return { isOpen: true, slots };
}
