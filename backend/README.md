# BookEthio backend

The API server for the BookEthio app: TypeScript, Fastify, Zod, Drizzle and PostgreSQL. Design: [docs/superpowers/specs/2026-12-08-backend-design.md](../docs/superpowers/specs/2026-12-08-backend-design.md).

## What you need

- Node.js 26 (`.nvmrc`)
- pnpm 12
- Docker (for the database and the tests)

## First run

```bash
cd backend
cp .env.example .env                 # then set JWT_SECRET (openssl rand -hex 32) and POSTGRES_PASSWORD
docker compose up -d db              # PostgreSQL 18 on localhost:5432
pnpm install
pnpm db:migrate                      # apply database migrations
pnpm dev                             # API on http://localhost:3000, reloads on save
```

Check it: `curl localhost:3000/health/ready` should print `{"status":"ok","db":"ok"}`.

API docs (development only): http://localhost:3000/docs

### Run everything in Docker instead

```bash
docker compose up -d --build         # database + API; migrations run on start
docker compose logs -f api
docker compose down                  # stop (data is kept in the pgdata volume)
```

## Run the app against this server

**Easiest: over the USB cable** (no Wi-Fi setup, no firewall change). Turn on USB debugging on the phone, plug it in, then:

```bash
adb reverse tcp:3000 tcp:3000                                   # phone's localhost:3000 → this PC
cd app
flutter run --dart-define=API_URL=http://localhost:3000
```

Debug builds may use plain `http`; release builds are HTTPS-only. The login code is printed in the server's log (`[mock SMS] login code for …`).

Other ways:

```bash
flutter run --dart-define=API_URL=http://<your-PC-IP>:3000      # same Wi-Fi; open port 3000 in the firewall
flutter run --dart-define=API_URL=http://10.0.2.2:3000          # Android emulator
```

## Login (phone + OTP)

The flow the app follows:

1. `POST /auth/otp/send` `{ phone }` sends a 6-digit code, valid for 5 minutes. In development there's no SMS: the code is printed in the `pnpm dev` log as `[mock SMS] login code for +2519*****344: 123456`.
2. `POST /auth/otp/verify` `{ phone, code }` returns `{ user, tokens }`. New users get `isNewUser: true`.
3. `POST /auth/complete-profile` `{ phone, accountType, name, photoUrl? }`, with the token from step 2. The app calls this after **every** login, so the stored role wins:
   - new users choose `CUSTOMER` or `PROVIDER`
   - a customer may upgrade to provider
   - providers and admins keep their role
   - nobody can choose `ADMIN`
4. `POST /auth/refresh` `{ refreshToken }` swaps the token for a new pair. Each refresh token works once; reusing one ends the whole session.
5. `POST /auth/logout` `{ refreshToken }` returns 204.

Limits:

- one code per phone every 30 s, at most 5 per hour, at most 5 wrong guesses per code
- 30 OTP requests per minute per IP (generous, because many users share carrier IPs)

Error codes:

| Code                                                            | Meaning                                                      |
| --------------------------------------------------------------- | ------------------------------------------------------------ |
| `OTP_INVALID` / `OTP_EXPIRED` / `OTP_NONE` / `OTP_MAX_ATTEMPTS` | Wrong, old, missing or over-guessed code                     |
| `OTP_COOLDOWN` / `OTP_RATE_LIMITED`                             | Asked too soon or too often; see `details.retryAfterSeconds` |
| `UNAUTHORIZED` / `TOKEN_EXPIRED` / `TOKEN_REVOKED`              | Sign in again                                                |
| `ACCOUNT_DISABLED` / `PROFILE_INCOMPLETE` / `FORBIDDEN`         | Not allowed                                                  |
| `REFRESH_INVALID` / `REFRESH_EXPIRED` / `REFRESH_REUSED`        | The refresh token can't be used                              |

Protect a route with `requireAuth(deps, { roles?, allowOnboarding? })` from `src/lib/auth/guard.ts`, and read the user with `authOf(request)`.

### Create the first admin

```bash
pnpm admin:create --phone 0911223344 --name "Your Name"           # local (reads .env)
docker compose exec api node dist/cli/create-admin.js --phone 0911223344 --name "Your Name"
```

Then sign in with that phone in the app.

## Categories and providers

| Route                                                                                | Who      | What                                                                                                                                                        |
| ------------------------------------------------------------------------------------ | -------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `GET /categories`                                                                    | anyone   | Active categories with English and Amharic names                                                                                                            |
| `GET /providers`                                                                     | anyone   | Search (`q`), filter (`category`, `location`), sort (`recent`, `rating`, `price`, `popular`), page (`limit` ≤ 50, `offset`). Returns `{ providers, total }` |
| `GET /providers/:id`                                                                 | anyone   | A provider's page with its bookable services, cheapest first                                                                                                |
| `POST /providers/me`                                                                 | provider | Onboarding: business, services and weekly hours in one go. Live right away                                                                                  |
| `GET` / `PATCH /providers/me`                                                        | provider | Read or edit your business. The share-link `slug` never changes                                                                                             |
| `GET` / `POST /providers/me/services`, `PATCH` / `DELETE /providers/me/services/:id` | provider | Your services. Prices in ETB, stored as santim. Delete keeps the row for booking history                                                                    |
| `GET` / `PUT /providers/me/availability`                                             | provider | Weekly hours (`"HH:mm"`, optional break) and days off (`YYYY-MM-DD`). Saving replaces both                                                                  |

Customers only see businesses that are new or verified, whose owner's account is active and that offer at least one bookable service. Suspended and rejected businesses are hidden.

| Code                 | Status | When                                                                    |
| -------------------- | ------ | ----------------------------------------------------------------------- |
| `BUSINESS_NOT_FOUND` | 404    | A provider who hasn't finished onboarding calls a `/providers/me` route |
| `BUSINESS_EXISTS`    | 409    | Onboarding runs a second time; the first business is left as it was     |
| `NOT_FOUND`          | 404    | Unknown, hidden or malformed provider or service id                     |
| `VALIDATION_ERROR`   | 400    | Bad input; `details` names each field, e.g. `workingHours.0.closeTime`  |

## Bookings and notifications

| Route                                                                                           | Who                  | What                                                                                                  |
| ----------------------------------------------------------------------------------------------- | -------------------- | ----------------------------------------------------------------------------------------------------- |
| `GET /providers/:id/availability?serviceId&days`                                                | anyone               | Free slots, every 30 minutes, Addis Ababa time, for `days` (1–60, default 14) from today              |
| `POST /bookings`                                                                                | customer or provider | Book a slot. Optional `notes`, and `guestName` / `guestPhone` to book for someone else                |
| `GET /me/bookings`                                                                              | customer or provider | Your bookings, latest first. Status is lowercase: `pending`, `confirmed`, `completed`, `cancelled`    |
| `PATCH /me/bookings/:id`                                                                        | customer or provider | `{ status: "CANCELLED" }` or `{ scheduledAt }` to move it, before it starts                           |
| `GET /providers/me/bookings?status&from&to`                                                     | provider             | Your appointments. Dates are Addis `YYYY-MM-DD`; default 30 days back to 60 ahead                     |
| `PATCH /providers/me/bookings/:id`                                                              | provider             | Accept, decline, start (from 15 min before), complete or no-show (after start), cancel (before start) |
| `GET /me/notifications`, `PATCH /me/notifications/:id/read`, `PATCH /me/notifications/read-all` | signed in            | In-app notifications, newest first, with `unreadCount`                                                |
| `GET` / `PUT /me/notifications/preferences`                                                     | signed in            | `{ inAppNotificationsEnabled }`                                                                       |

Rules:

- A slot needs at least 60 minutes' notice and can be at most 60 days ahead.
- A paused, suspended or rejected business takes no bookings.
- The price and length are copied when the booking is made, so later edits don't change it.
- The database refuses overlapping bookings at one business (an exclusion constraint), so two people can never get the same time.
- One customer may hold at most 3 upcoming bookings at one business.
- For a booking made for someone else, the provider sees the guest's name and phone (or the booker's phone if no guest phone was given), plus `bookedBy`.

| Code                        | Status | When                                                                                        |
| --------------------------- | ------ | ------------------------------------------------------------------------------------------- |
| `SLOT_TAKEN`                | 409    | Someone else holds that time                                                                |
| `SLOT_UNAVAILABLE`          | 409    | Not one of the business's open slots (grid, hours, break, day off, notice, too far, paused) |
| `OWN_BUSINESS`              | 409    | A provider booking their own business                                                       |
| `TOO_MANY_BOOKINGS`         | 409    | A 4th upcoming booking at the same business                                                 |
| `INVALID_STATUS_TRANSITION` | 409    | A status change the rules don't allow, or at the wrong time                                 |
| `BOOKING_NOT_FOUND`         | 404    | Not your booking, or an unknown id                                                          |

### Safe retries: `Idempotency-Key`

`POST /bookings` accepts an optional `Idempotency-Key` header: 1–100 letters, digits, `-` or `_`. The app sends one random key per booking attempt.

- **Same user, same key, same request:** the first booking comes back (201) with the header `Idempotent-Replayed: true`. No second booking or notification is created. A double tap at the same moment gets the same booking for both taps.
- **Same key, different request:** 409 `IDEMPOTENCY_KEY_REUSED`.
- **A failed attempt** (`SLOT_TAKEN`, `SLOT_UNAVAILABLE`, …) is not remembered, so a retry gets a fresh answer.
- **Keys expire after 24 hours.** Keys belong to one user.
- **No header:** works as before.

This follows Stripe's design. The sources are in `docs/ENGINEERING-PRINCIPLES.md`, decision 3.

### Demo providers

Six sample businesses (barbers, beauty, gym, clinic, car care) so testers and app reviewers see a full app, plus a demo customer (`+251911000010`) with three upcoming bookings, one made for someone else. Safe to run twice; refuses to run in production.

```bash
pnpm db:seed-demo
```

## Admin

Every `/admin/*` route needs a signed-in **admin**. Anyone else gets 401 (not signed in) or 403. The role is read from the database on every request, so a removed admin loses access at once.

| Route                                                           | What                                                                                                     |
| --------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------- |
| `GET /admin/users?q&role&limit&offset`                          | Users, newest first. `q` searches name and phone                                                         |
| `PATCH /admin/users/:id/status`                                 | `{ isActive }`. Suspending signs the user out everywhere at once                                         |
| `GET /admin/businesses?q&status&limit&offset`                   | Every business, suspended and rejected included, with owner, services, hours and booking count           |
| `PATCH /admin/businesses/:id/status`                            | `{ status }`: `PENDING`, `APPROVED` (shows as verified), `SUSPENDED` (hidden from customers), `REJECTED` |
| `GET /admin/bookings?q&status&limit&offset`                     | Every booking. Status uses the app's four: in-progress shows as confirmed, no-show as cancelled          |
| `GET` / `POST /admin/categories`, `PATCH /admin/categories/:id` | Categories with business counts; add, rename, change icon, hide                                          |
| `GET /admin/overview`                                           | Totals, latest bookings, businesses waiting for review, recent admin activity                            |
| `GET /admin/reports`                                            | Totals and bookings by status                                                                            |

`limit` is 1–200 (default 100).

**Audit log.** Every change an admin makes (suspend, restore, business status, category) is written to `admin_audit_log` in the same transaction as the change: who, what, which record, and from/to. The database refuses to edit or delete those rows. Setting something to the value it already has writes nothing.

| Code                 | Status | When                                     |
| -------------------- | ------ | ---------------------------------------- |
| `CANNOT_CHANGE_SELF` | 409    | An admin suspending their own account    |
| `CATEGORY_EXISTS`    | 409    | A category with that name already exists |
| `NOT_FOUND`          | 404    | Unknown user, business or category       |

Why it works this way: `docs/ENGINEERING-PRINCIPLES.md`, decisions 7–9.

## Scripts

| Command                             | What it does                                                                    |
| ----------------------------------- | ------------------------------------------------------------------------------- |
| `pnpm dev`                          | Start with auto-reload                                                          |
| `pnpm build` / `pnpm start`         | Compile to `dist/` / run the compiled server                                    |
| `pnpm test`                         | All tests (starts a real PostgreSQL in Docker)                                  |
| `pnpm test:coverage`                | Tests + coverage report in `coverage/` (CI fails below the thresholds)          |
| `pnpm lint` / `pnpm typecheck`      | ESLint (strict) / TypeScript                                                    |
| `pnpm format` / `pnpm format:check` | Prettier                                                                        |
| `pnpm db:generate`                  | Create a migration from changes to `src/db/schema.ts`                           |
| `pnpm db:migrate`                   | Apply migrations to `DATABASE_URL`                                              |
| `pnpm db:seed-demo`                 | Add the six demo providers and the demo customer's bookings (not in production) |
| `pnpm db:prune-idempotency`         | Delete request keys older than 24 hours. Run daily once hosted                  |

## How the code is organised

```
src/
  app.ts            builds the Fastify app (shared by the server and tests)
  server.ts         starts it, shuts down cleanly on Ctrl+C / SIGTERM
  config.ts         every setting, checked at startup
  db/               connection, tables (schema.ts), migrations runner
  lib/              errors, error handler, logging
  modules/<area>/   routes + rules + schemas for one area (auth, bookings, …)
test/               shared test setup (real PostgreSQL via Testcontainers)
drizzle/            migration files: committed, never edited after merge
```

## Rules every change follows

- Every error the API returns is `{ error, code, details? }`. Throw `AppError` (or `badRequest`, `notFound`, `conflict`, …) from `src/lib/errors.ts`.
- Responses must match exactly what the Flutter app parses (`app/lib/models`, `app/lib/services`).
- Never log tokens, OTP codes or full phone numbers (`maskPhone` in `src/lib/logger.ts`).
- Tests first. CI checks format, lint, types, tests with coverage, the build and the Docker image on every pull request.
- Commit messages follow Conventional Commits (`feat:`, `fix:`, `chore:` …); the hooks enforce it and scan for secrets.
