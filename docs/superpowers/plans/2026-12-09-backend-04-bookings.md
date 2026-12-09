# Backend Piece 4: Time Slots, Bookings and Notifications Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:**
- Customers see a provider's free time slots and book one, for themselves or for someone else.
- Customers can cancel or move their bookings.
- Providers accept, decline, start, complete or mark a no-show.
- Both sides get in-app notifications.
- All of it matches exactly what the app already sends and parses.

**Architecture:**
- New tables `bookings`, `notifications` and `notification_prefs`. A hand-written migration adds the `btree_gist` exclusion constraint, so the database itself refuses double bookings.
- A pure slot engine, `modules/bookings/slots.ts`: no database, fully unit-tested.
- `modules/bookings/` holds the services and routes for customers (`/bookings`, `/me/bookings`) and providers (`/providers/me/bookings`).
- `modules/notifications/` holds `notify()`, which every booking change calls inside its own transaction, plus the five `/me/notifications*` routes.
- `GET /providers/:id/availability` joins the public provider routes.

**Tech Stack:** no new dependencies.

**Spec:** `docs/superpowers/specs/2026-12-08-backend-design.md` §8.1 (tables), §8.2 (slots), §8.3 (lifecycle), §8.4 (no double bookings), §8.5 (notifications), §9 (endpoints). Product decisions are in `docs/BUSINESS-PLAN.md`. "Booking for someone else" was chosen on 2026-12-09.

**Not in this piece:**
- The **Chapa booking fee** and no-show protection. They need the company's merchant account and their own piece. Nothing here blocks them: a booking will later get a `PAYMENT_PENDING` step in front of `PENDING`/`CONFIRMED`.
- Ethiopian time display, "free today" and earnings.
- The app's "book for someone" screen. It comes on the app-wiring days; the API is ready for it here.

## Global Constraints

- **Branch and commits:**
  - Branch `feat/backend-bookings` from `main`.
  - Small Conventional Commits with lowercase subjects, authored by the owner, **no Co-Authored-By trailer**. Push after every commit.
  - PR at the end. Fast-forward merge into `main` locally once every check is green, GitGuardian included.
- **Guard:** `requireAuth` goes on `onRequest`.
  - `/providers/me/bookings*` needs `roles: ['PROVIDER']`.
  - `/bookings` and `/me/bookings*` need `roles: ['CUSTOMER', 'PROVIDER']`: a provider can book another business.
  - `/me/notifications*` takes any completed profile.
- **Time:**
  - All slot math is in `Africa/Addis_Ababa`, a fixed UTC+3 with no daylight saving. Times on the wire are UTC ISO-8601 strings with a `Z`.
  - "Today" is `addisToday(now)`. `now` always comes from `deps.now`, never `new Date()` directly, so tests can move the clock.
- **Slot rules (§8.2):**
  - Candidates every **30 minutes** from the day's open time.
  - A slot is valid only if `start + service duration ≤ close` and it doesn't overlap the break.
  - A slot is `available: false` when `start < now + 60 minutes`, or when it overlaps an active booking (`PENDING`, `CONFIRMED`, `IN_PROGRESS`).
  - A day is closed (`isOpen: false, slots: []`) when there is no `working_hours` row for its weekday, the date is a day off, the business is paused (`acceptingBookings = false`), or its status is `SUSPENDED`/`REJECTED`.
  - `days` is 1–60, default 14, starting at today.
- **Booking window:** from now + 60 min up to **60 days** ahead (Addis dates). Anything else is 409 `SLOT_UNAVAILABLE`.
- **Wire shapes, using the app's exact field names:**
  - **Availability** (`ProviderAvailabilityModel.fromApi`):
    - `{ days: [{ date: "YYYY-MM-DD", isOpen, slots: [{ id, start, available }] }] }`
    - `id` is the slot's start ISO string.
  - **Customer booking** (`CustomerBookingModel.fromApi`):
    - `{ id, reference, status, scheduledAt, priceETB, notes, provider: { id, name, location }, service: { id, name, durationMinutes }, guestName, guestPhone }`
    - `status` is lowercase, per the §8.3 mapping: `PENDING`→`pending`; `CONFIRMED`/`IN_PROGRESS`→`confirmed`; `COMPLETED`→`completed`; `CANCELLED`/`NO_SHOW`→`cancelled`.
  - **Provider appointment** (`ProviderAppointmentModel.fromApi`):
    - `{ id, reference, customerName, customerPhone, serviceName, start, durationMinutes, priceETB, status, notes, bookedBy }`
    - `status` is uppercase.
    - For a booking made for someone else, `customerName`/`customerPhone` are the **guest's** (the person who walks in). `customerPhone` falls back to the booker's phone when no guest phone was given. `bookedBy` is `{ name, phone }` of the account holder, or `null` when they booked for themselves.
  - **Notification** (`AppNotification.fromApi`): `{ id, type, title, body, bookingId, readAt, createdAt }`. The list is `{ notifications, unreadCount }`.
  - **Preferences:** `{ inAppNotificationsEnabled }`.
- **Request bodies:**
  - **`POST /bookings`:**
    - Fields: `{ providerId (uuid), serviceId (uuid), scheduledAt (ISO datetime with offset), notes? (≤ 500), guestName? (1–80, trimmed), guestPhone? }`.
    - `guestPhone` is normalized with `normalizeEthiopianPhone`; invalid gives 400 `details.guestPhone`.
    - `guestPhone` without `guestName` gives 400 `details.guestName`.
  - **`PATCH /me/bookings/:id`:** exactly one of `{ status: 'CANCELLED' }` or `{ scheduledAt }`. Anything else gives 400 `VALIDATION_ERROR`.
  - **`PATCH /providers/me/bookings/:id`:** `{ status }`, one of `CONFIRMED, IN_PROGRESS, COMPLETED, NO_SHOW, CANCELLED`.
  - **Mark-read routes:** the app sends the body `{}`. Accept an empty object.
- **Lifecycle (§8.3), all enforced server-side.** Anything else is 409 `INVALID_STATUS_TRANSITION`:
  - **New booking:** `CONFIRMED` if `instantBooking`, else `PENDING`.
  - **Provider accept:** `PENDING→CONFIRMED`.
  - **Provider decline:** `PENDING→CANCELLED`. The customer gets `BOOKING_DECLINED`.
  - **Provider start:** `CONFIRMED→IN_PROGRESS`, from 15 min before start.
  - **Provider complete:** `CONFIRMED|IN_PROGRESS→COMPLETED`, at or after start.
  - **Provider no-show:** `CONFIRMED→NO_SHOW`, at or after start.
  - **Provider cancel:** `CONFIRMED→CANCELLED`, before start. The customer gets `BOOKING_CANCELLED`.
  - **Customer cancel:** `PENDING|CONFIRMED→CANCELLED`, before start. The provider gets `BOOKING_CANCELLED`.
  - **Customer reschedule:** `PENDING|CONFIRMED`, before start.
    - The new slot passes the same checks as a new booking.
    - Status becomes `CONFIRMED` if `instantBooking`, else `PENDING`.
    - The provider gets `BOOKING_RESCHEDULED`.
  - `cancelled_by` records `CUSTOMER` or `PROVIDER`.
- **Errors the app shows:**
  - 409 `SLOT_TAKEN`: overlap with an active booking, caught from the exclusion violation `23P01`.
  - 409 `SLOT_UNAVAILABLE`: not on the 30-minute grid, outside hours, in the break, on a day off, closed, paused, too soon or too far.
  - 404 `NOT_FOUND`: provider not visible, or the service isn't one of its active ones.
  - 404 `BOOKING_NOT_FOUND`: not your booking, or a bad id.
  - 409 `OWN_BUSINESS`: a provider booking their own business.
  - 409 `TOO_MANY_BOOKINGS`.
- **Booking copies** `price_santim` and `duration_mins` from the service at booking time. `ends_at = starts_at + duration`, and a reschedule keeps the copied duration. `reference` is `BE-` plus 6 characters from `ABCDEFGHJKLMNPQRSTUVWXYZ23456789`, unique, retried on collision.
- **Notifications:**
  - Created through `notify(tx, …)` inside the same transaction as the change. Skipped when the recipient's `in_app_enabled` is false.
  - Who gets what: the provider (business owner) gets `BOOKING_REQUESTED` on every new booking, whether instant or not. The customer gets `BOOKING_CONFIRMED` only when a provider accepts.
  - Copy is English for now (Amharic comes with the app's language work): title plus a body naming the service and the Addis time, formatted by `formatAddisDateTime`.
- **Privacy:** never log phones, guest names or notes. Only the slot id and booking id go in logs.

## Review Focus

1. **Two customers tap the same slot at the same moment:** exactly one gets 201, the other gets 409 `SLOT_TAKEN`, and there is no 500. The database constraint decides. Test in Task 4 with `Promise.all`.
2. **A customer reschedules onto a slot that overlaps their own current booking** (e.g. moving 10:00 to 10:30 for a 60-minute service): allowed, because the row moves in place and the constraint doesn't compare a row with itself. Test in Task 5.
3. **A day off, a paused business, or a change to the provider's hours after bookings exist:** availability shows closed or unavailable, new bookings get `SLOT_UNAVAILABLE`, and existing bookings are untouched. Tests in Tasks 3 and 4.
4. **A booking for someone else:** the provider's list shows the guest's name and phone, the customer's list shows `guestName`, and the booker still receives the notifications. When the guest phone is missing, the provider gets the booker's phone. Tests in Tasks 4 and 6.
5. **One user griefing a small barber by filling the day:** the fourth active upcoming booking by the same customer at the same business is refused with 409 `TOO_MANY_BOOKINGS`. Cancelled and past bookings don't count. Test in Task 4. *(Claude's call: limit 3, to be revisited when the booking fee arrives.)*

## File map

```
backend/drizzle/0004_bookings.sql                       # Task 1 (generated)
backend/drizzle/0005_bookings_no_overlap.sql            # Task 1 (custom: exclusion constraint)
backend/src/db/schema.ts                                # Task 1: + bookings, notifications, notification_prefs
backend/src/lib/clock-time.ts                           # Task 1: + addisDayStart, formatAddisDateTime, addDays
backend/src/lib/db-errors.ts                            # Task 1: + isExclusionViolation
backend/src/modules/notifications/{service,routes,schemas}.ts   # Task 2
backend/src/modules/bookings/slots.ts                   # Task 3: pure slot engine
backend/src/modules/bookings/availability.service.ts    # Task 3
backend/src/modules/bookings/schemas.ts                 # Tasks 3–6
backend/src/modules/bookings/booking.service.ts         # Tasks 4–6: create, customer changes, provider changes
backend/src/modules/bookings/routes-customer.ts         # Tasks 4–5
backend/src/modules/bookings/routes-provider.ts         # Task 6
backend/src/modules/providers/routes-public.ts          # Task 3: + availability route
backend/test/helpers/bookings.ts                        # Task 4: bookSlot() fixture
backend/test/contract/bookings.contract.ts              # Tasks 2–6
```

---

### Task 1: Tables, constraint and time helpers

**Files:** schema, migrations 0004 and 0005, `lib/clock-time.ts`, `lib/db-errors.ts`, and their tests.

**Interfaces:**
- **Produces:**
  - **Tables:**
    - `bookingStatus` enum: `PENDING, CONFIRMED, IN_PROGRESS, COMPLETED, CANCELLED, NO_SHOW`.
    - `cancelledBy` enum: `CUSTOMER, PROVIDER`.
    - `bookings`:
      - Columns: `id` uuid pk; `reference` unique; `customerId` FK users; `businessId` FK businesses cascade; `serviceId` FK services; `startsAt`/`endsAt` timestamptz; `status`; `priceSantim` int; `durationMins` smallint; `notes`; `guestName`; `guestPhone`; `cancelledBy`; `createdAt`/`updatedAt`.
      - Indexes on `(businessId, startsAt)` and `(customerId, startsAt)`.
      - Check `endsAt > startsAt`.
    - `notifications`: `id`, `userId` FK cascade, `type` text, `title`, `body`, `bookingId` FK set null, `readAt`, `createdAt`. Index on `(userId, createdAt desc)`.
    - `notificationPrefs`: `userId` pk FK cascade, `inAppEnabled` bool default true.
  - **Types:** `Booking`, `BookingStatus`, `Notification`.
  - **Helpers:**
    - `addisDayStart(date: string): Date` returns the UTC instant of 00:00 Addis.
    - `addDays(date: string, n: number): string`.
    - `addisWeekday(date: string): number`, where 0 is Sunday.
    - `formatAddisDateTime(d: Date): string`.
    - `isExclusionViolation(err, constraint?)`.
  - **Constant:** `ACTIVE_STATUSES = ['PENDING','CONFIRMED','IN_PROGRESS'] as const`, exported from `db/schema.ts`.

- [ ] **Step 1: Write the failing tests**
  - `clock-time.test.ts`:
    - `addisDayStart('2026-12-09').toISOString() === '2026-12-08T21:00:00.000Z'`
    - `addDays('2026-12-31', 1) === '2027-01-01'`
    - `addisWeekday('2026-12-09') === 3`
    - `formatAddisDateTime(new Date('2026-12-09T12:30:00Z')) === 'Wed, Dec 9, 3:30 PM'`, with a plain space (ICU's U+202F is replaced).
  - `db-errors.test.ts`: `isExclusionViolation` is true for `{ code: '23P01', constraint_name: 'bookings_no_overlap' }` and false for `23505`.
  - `bookings-schema.test.ts` (real DB):
    - Two active bookings for one business whose ranges overlap: the second insert rejects with `23P01`.
    - Same overlap, but the first is `CANCELLED`: it succeeds.
    - Back-to-back (10:00–10:30, then 10:30–11:00): it succeeds.
- [ ] **Step 2:** Run `pnpm vitest run src/lib src/db`. Expected: FAIL (missing exports and tables).
- [ ] **Step 3: Implement**
  - Add the tables, then `pnpm db:generate --name bookings`.
  - Create the custom migration `0005_bookings_no_overlap.sql` with `pnpm drizzle-kit generate --custom --name bookings_no_overlap`. Body:
    ```sql
    ALTER TABLE bookings ADD CONSTRAINT bookings_no_overlap EXCLUDE USING gist (
      business_id WITH =, tstzrange(starts_at, ends_at, '[)') WITH &&
    ) WHERE (status IN ('PENDING','CONFIRMED','IN_PROGRESS'));
    ```
  - `btree_gist` already exists from 0000.
  - Add `bookings`, `notifications` and `notification_prefs` to `resetDb`'s truncate list.
- [ ] **Step 4:** Run the same command. Expected: PASS. Then `pnpm typecheck && pnpm lint`. Expected: clean.
- [ ] **Step 5: Commit:** `feat(db): add bookings and notifications tables with a no-overlap constraint`.

### Task 2: Notifications: `notify()` and the five `/me/notifications*` routes

**Files:** `modules/notifications/{service,routes,schemas}.ts`, `notifications.test.ts`, contract. Register in `app.ts`.

**Interfaces:**
- **Produces:**
  - `notify(tx: Tx, n: { userId: string; type: NotificationType; title: string; body: string; bookingId: string | null }): Promise<void>`. It inserts nothing when prefs say off.
  - `NotificationType = 'BOOKING_REQUESTED' | 'BOOKING_CONFIRMED' | 'BOOKING_DECLINED' | 'BOOKING_CANCELLED' | 'BOOKING_RESCHEDULED'`.
  - `Tx` is the transaction type (`Parameters<Parameters<Db['transaction']>[0]>[0]`). Export it from `db/client.ts` if it isn't already.
- **Routes:**
  - `GET /me/notifications?limit&offset`: limit 1–100, default 50. Newest first. Returns `{ notifications, unreadCount }`, where `unreadCount` counts every unread notification, not only the page.
  - `PATCH /me/notifications/:id/read`: sets `readAt` once, so repeating it keeps the first time. Another user's notification or a bad id is 404 `NOT_FOUND`. Returns the notification.
  - `PATCH /me/notifications/read-all`: returns `{ updated: n }`. Register it **before** `/:id/read`; a test proves the order.
  - `GET` and `PUT /me/notifications/preferences`: `{ inAppNotificationsEnabled }`. The default is true when there's no row. PUT upserts.

- [ ] **Step 1: Write the failing tests** (`notifications.test.ts`, via `notify` on a real transaction, then HTTP):
  - The list is newest first, and `unreadCount` is correct with `limit=1`.
  - Mark-read sets `readAt`; repeating it keeps the first `readAt`.
  - Another user's id gives 404, and a bad uuid gives 404.
  - Read-all updates only the caller's notifications.
  - Preferences default to true. After PUT false, `notify` inserts nothing for that user.
  - No token gives 401.
  - The PATCH body `{}` is accepted.
  - Every response parses with the contract.
- [ ] **Step 2:** Run `pnpm vitest run src/modules/notifications`. Expected: FAIL.
- [ ] **Step 3:** Implement the service, routes and schemas, and register them in `app.ts`.
- [ ] **Step 4:** Run the same command. Expected: PASS.
- [ ] **Step 5: Commit:** `feat(notifications): add in-app notifications and preferences`.

### Task 3: Slot engine and `GET /providers/:id/availability`

**Files:** `bookings/slots.ts`, `slots.test.ts`, `bookings/availability.service.ts`, `availability.test.ts`, and the route in `providers/routes-public.ts`.

**Interfaces:**
- **Consumes:** the Task 1 helpers, and `PublicProvidersService`'s visibility rule. Expose it as `findVisibleBusiness(db, id): Promise<Business | null>` in `public.service.ts`, reusing `visible()`.
- **Produces:**
  - `daySlots(input: { date: string; hours: WorkingHour | null; isDayOff: boolean; durationMins: number; busy: { start: Date; end: Date }[]; now: Date }): { isOpen: boolean; slots: { start: Date; available: boolean }[] }` is a pure function.
  - `AvailabilityService.forProvider(providerId: string, serviceId: string, days: number)`.
  - `checkSlot(...)` is reused by Task 4. It answers "is `scheduledAt` a valid, open, bookable slot for this business and service", ignoring other bookings, because the constraint covers those. Shape: `checkSlot(tx, business, durationMins, startsAt, now): Promise<boolean>`.

- [ ] **Step 1: Write the failing tests**
  - `slots.test.ts` (pure):
    - 08:00–10:00 with a 30-min service gives 4 slots: 08:00, 08:30, 09:00, 09:30.
    - With a 60-min service it gives 3, the last at 09:00.
    - A 12:00–13:00 break drops the slots that overlap it, including 11:30 for a 60-min service.
    - A slot at now + 59 min is unavailable; one at now + 60 min is available.
    - A busy 09:00–09:30 marks only the 09:00 slot unavailable for a 30-min service, and both 08:30 and 09:00 for a 60-min service.
    - `hours: null` or a day off gives `isOpen: false` and no slots.
  - `availability.test.ts` (HTTP; clock `TEST_START` = Tue 2026-12-08 12:00 Addis):
    - `days=3` gives 3 days starting `2026-12-08`.
    - Today's 12:30 slot is unavailable and 13:00 is available.
    - Sunday is closed under the default week.
    - A day off is closed.
    - `acceptingBookings=false` makes every day closed.
    - A `SUSPENDED` business gives 404.
    - A deleted service gives 404.
    - `days=61` gives 400.
    - The slot `id` equals `start`, and every `start` ends with `Z`.
    - An existing booking makes its slot unavailable. Insert the row directly; the fixture arrives in Task 4.
- [ ] **Step 2:** Run `pnpm vitest run src/modules/bookings`. Expected: FAIL.
- [ ] **Step 3: Implement**
  - Load the week, the days off in range and the active bookings in range in **three** queries for the whole range, not one per day.
  - `/providers/me` must still win over `/providers/:id/availability`.
- [ ] **Step 4:** Run the same command. Expected: PASS.
- [ ] **Step 5: Commit:** `feat(bookings): show free time slots for a provider's service`.

### Task 4: `POST /bookings`, including booking for someone else

**Files:** `bookings/schemas.ts`, `booking.service.ts` (`create`), `routes-customer.ts`, `create-booking.test.ts`, `test/helpers/bookings.ts`. Register in `app.ts`.

**Interfaces:**
- **Consumes:** `checkSlot`, `findVisibleBusiness`, `notify`, `isExclusionViolation`.
- **Produces:**
  - `BookingService.create(user: AuthContext, body: CreateBookingBody): Promise<CustomerBooking>`.
  - `toCustomerBooking(row, business, service)`.
  - The test fixture `bookSlot(t, { customerToken, providerId, serviceId, scheduledAt, ...extra })`.

- [ ] **Step 1: Write the failing tests** (`create-booking.test.ts`):
  - **Instant booking on:** 201, status `confirmed`, `reference` matches `/^BE-[A-HJ-NP-Z2-9]{6}$/`, and `priceETB` and `service.durationMinutes` are copied. The provider gets one `BOOKING_REQUESTED`; the customer gets none.
  - **Instant booking off:** status `pending`.
  - **Editing the service price afterwards** doesn't change the booking's `priceETB`.
  - **Overlapping times:** a second booking at the same time gives 409 `SLOT_TAKEN`. Two simultaneous requests (`Promise.all`) give exactly one 201 and one 409.
  - **`SLOT_UNAVAILABLE` for each of:**
    - 10:15 (off the grid)
    - before open
    - inside the break
    - a day off
    - now + 30 min
    - 61 days ahead
    - a paused business
  - **Not bookable:** an unknown provider gives 404 `NOT_FOUND`, and another business's service gives 404 `NOT_FOUND`.
  - **Own business:** the provider booking their own business gives 409 `OWN_BUSINESS`.
  - **Too many bookings:** the 4th active upcoming booking at the same business gives 409 `TOO_MANY_BOOKINGS`. After cancelling one (direct DB update), it succeeds.
  - **Booking for someone else:**
    - `guestName: 'Almaz'`, `guestPhone: '0911223344'` is stored as `+251911223344` and returned in `guestName`/`guestPhone`.
    - `guestPhone` alone gives 400 `details.guestName`.
    - A bad phone gives 400 `details.guestPhone`.
  - **Bad request:** no token gives 401. An unknown body field is ignored (Zod strips it); assert that it isn't echoed.
  - Every 201 response parses with `customerBookingContract`.
- [ ] **Step 2:** Run `pnpm vitest run src/modules/bookings/create-booking.test.ts`. Expected: FAIL.
- [ ] **Step 3: Implement**
  - Do the whole thing in one transaction: check the slot, enforce the limit, insert (retry the reference on a unique violation, at most 5 tries) and notify.
  - Map `23P01` to `SLOT_TAKEN`.
  - Never log the body.
- [ ] **Step 4:** Run the same command. Expected: PASS.
- [ ] **Step 5: Commit:** `feat(bookings): let customers book a slot, for themselves or someone else`.

### Task 5: Customer bookings: `GET` and `PATCH /me/bookings`

**Files:** `booking.service.ts` (`listMine`, `cancelMine`, `rescheduleMine`), `routes-customer.ts`, `my-bookings.test.ts`.

**Interfaces:**
- `GET /me/bookings` returns `{ bookings }`, newest `scheduledAt` first, at most 100. It shows the caller's bookings only, including bookings at deleted services, which keep the service name.

- [ ] **Step 1: Write the failing tests:**
  - The list holds only the caller's bookings, in order.
  - `IN_PROGRESS` shows as `confirmed` and `NO_SHOW` as `cancelled` (set by direct DB update).
  - A soft-deleted service still shows its name.
  - **Cancel:** gives `cancelled` and `cancelled_by=CUSTOMER`, and the provider gets `BOOKING_CANCELLED`. The freed slot can be booked again.
  - **Cancel after start:** 409 `INVALID_STATUS_TRANSITION`. Cancelling a cancelled booking also gives 409.
  - **Reschedule to a free slot:** new `scheduledAt`, `pending` when not instant, and the provider gets `BOOKING_RESCHEDULED`.
  - **Reschedule onto an overlap with its own old time:** succeeds (Review Focus 2).
  - **Reschedule onto another booking:** 409 `SLOT_TAKEN`. Onto a day off: 409 `SLOT_UNAVAILABLE`.
  - **Bad body:** `{status:'CANCELLED', scheduledAt}` gives 400, `{}` gives 400, and `{status:'COMPLETED'}` gives 400.
  - **Another user's booking:** 404 `BOOKING_NOT_FOUND`.
- [ ] **Step 2:** Run `pnpm vitest run src/modules/bookings/my-bookings.test.ts`. Expected: FAIL.
- [ ] **Step 3:** Implement. Lock the row with `for update` inside the transaction before checking its status.
- [ ] **Step 4:** Run the same command. Expected: PASS.
- [ ] **Step 5: Commit:** `feat(bookings): let customers see, cancel and move their bookings`.

### Task 6: Provider bookings: `GET` and `PATCH /providers/me/bookings`

**Files:** `booking.service.ts` (`listForProvider`, `changeAsProvider`), `routes-provider.ts`, `provider-bookings.test.ts`.

**Interfaces:**
- `GET /providers/me/bookings?status&from&to`:
  - `status` is one uppercase value.
  - `from`/`to` are `YYYY-MM-DD` Addis dates, both inclusive. The default window is today − 30 days to today + 60 days.
  - Ordered by `start` ascending, at most 500.
  - Returns `{ bookings }` of provider appointments.
  - No business yet gives 404 `BUSINESS_NOT_FOUND`, as in piece 3.

- [ ] **Step 1: Write the failing tests:**
  - **List shape:** shows only this provider's bookings, and parses with `providerAppointmentContract`.
  - **Filters:** `status=PENDING` filters, and `from`/`to` bound the dates in Addis time. A booking at 23:30 Addis on the 9th belongs to the 9th.
  - **Booking for someone else:** `customerName`/`customerPhone` are the guest's, and `bookedBy` is the booker. Without a guest phone, `customerPhone` is the booker's. Without a guest, `bookedBy` is `null`.
  - **Accept:** `PENDING→CONFIRMED`, and the customer gets `BOOKING_CONFIRMED`.
  - **Decline:** `PENDING→CANCELLED`, and the customer gets `BOOKING_DECLINED`.
  - **Start:** `CONFIRMED→IN_PROGRESS` at start − 20 min gives 409; at start − 15 min it succeeds.
  - **Complete:** before start gives 409; after start it succeeds.
  - **No-show:** after start it succeeds.
  - **Cancel:** `CONFIRMED→CANCELLED` before start succeeds, and the customer gets `BOOKING_CANCELLED`.
  - **Other changes:** `COMPLETED→CONFIRMED` gives 409 `INVALID_STATUS_TRANSITION`.
  - **Other bookings:** another provider's booking gives 404 `BOOKING_NOT_FOUND`.
  - **Wrong role:** a customer token gives 403.
  - **Dashboard load:** `GET /providers/me`, `/providers/me/services`, `/providers/me/bookings` and `/me/notifications` all return 200 for a fresh provider. This is the phone-test regression.
- [ ] **Step 2:** Run `pnpm vitest run src/modules/bookings/provider-bookings.test.ts`. Expected: FAIL.
- [ ] **Step 3:** Implement the transition table as data: `{ from, to, when: 'beforeStart' | 'fromStartMinus15' | 'afterStart' | 'any', notify? }`. Use `for update` on the row.
- [ ] **Step 4:** Run the same command. Expected: PASS.
- [ ] **Step 5: Commit:** `feat(bookings): let providers accept, decline and finish bookings`.

### Task 7: Demo data, coverage, docs, progress and merge

- [ ] **Step 1: Seed demo bookings.** `seed-demo` adds a demo customer (`+251911000010`, "Demo Customer") with 3 bookings at `demo-*` providers: one confirmed tomorrow, one pending in 2 days, and one booked for a guest. Extend `seed-demo.test.ts`.
- [ ] **Step 2: Coverage.** `vitest.config.ts` gets thresholds 90/90/85/90 for `src/modules/bookings/**` and `src/modules/notifications/**`.
- [ ] **Step 3: Full check.** Run `pnpm typecheck && pnpm lint && pnpm test --coverage`. Expected: everything green, at or above the thresholds.
- [ ] **Step 4: Docs.**
  - `backend/README.md`: a "Bookings and notifications" section.
  - Root `README.md`: progress → **30%**.
  - `docs/ROADMAP.md`: note piece 4.
  - Commit: `docs: record bookings and notifications`.
- [ ] **Step 5: Merge.** Open the PR, wait for the checks (CodeQL and GitGuardian included), self-review the whole branch, fast-forward `main`, run the full suite on `main`, then push `main`.
