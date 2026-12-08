# ADR 0003: Time zone (Africa/Addis_Ababa, UTC+3)

- Status: accepted
- Date: 2026-12-08

## Context

Working hours ("08:30 to 19:00"), days off and time slots are local Ethiopian times. The app sends and receives ISO-8601 UTC timestamps. A mistake here shifts every booking by 3 hours.

## Decision

- Timestamps are stored as `timestamptz` (UTC) and sent as ISO-8601 UTC.
- Working hours and days off are stored as local wall-clock values (`HH:mm`, `YYYY-MM-DD`, day of week 0 = Sunday).
- All slot calculations happen in `Africa/Addis_Ababa`. Ethiopia has no daylight saving time, but we still use the named zone, never a hard-coded +3.
- The server never depends on the host machine's time zone.

## Consequences

- Tests must cover local midnight and day boundaries.
- If businesses outside Ethiopia are ever added, the zone becomes a per-business column. The design allows for that.
