# BookEthio backend: design

Status: approved by the owner on 2026-12-08
Date: 2026-12-08

## 1. Why we are building this

The original BookEthio server was lost in a PC format. The Flutter app was recovered in full, and it is the only record of what the server did. This backend rebuilds that server so the recovered app works again **without changing the app**, and builds it properly enough to serve real customers and providers in Ethiopia.

The owner's goals, in their words: an app for both iOS and Android that is "easy, simple to use on both customer and provider sides", "fast, efficient", solving real problems in Ethiopia, with AI features possibly added later, and "real engineered, not vibe coded", using all the standard engineering tools.

## 2. Goals, non-goals, anti-goals

**Goals**
- Every endpoint the app calls works with the exact request and response shapes the app expects.
- Correct booking logic: no double bookings, correct time slots in Ethiopian time, clear status rules.
- Secure phone + OTP login that is safe to put in front of real users.
- Fast on slow mobile networks: small responses, paging, quick queries.
- A professional toolchain: strict types, linting, tests against a real database, CI, migrations, Docker, API docs, logs.
- Easy to extend later with payments (Telebirr, Chapa), real SMS, push notifications, reviews and AI search.

**Non-goals (not in step 1)**
- Payments, real SMS delivery, push notifications, image uploads, reviews, favorites sync, maps. Each comes in a later step. The design leaves room for them.
- Hosting and going live (step 8).
- Any change to the Flutter app. App fixes start in step 2.

**Anti-goals (a failure even if it "works")**
- An endpoint that returns a shape the app can't read, even slightly (a renamed field, a different case).
- Two customers able to book the same provider at the same time.
- A user able to read or change another user's data, or anyone able to make themselves an admin.
- Untested code, or code only the original author can run.
- Secrets (keys, passwords) committed to git.

## 3. Approaches considered

| Approach | Trade-offs | Decision |
|---|---|---|
| **A. TypeScript + Node.js + PostgreSQL** | Same stack as the lost server (the app mentions its "Zod schemas"). Largest library and hosting ecosystem. Telebirr, Chapa and Ethiopian SMS gateways are plain HTTP APIs with Node examples. First-class AI SDKs. | **Chosen** by the owner |
| B. Dart server | One language with the app, but weak libraries for payments, SMS and AI, and fewer hosting options. | Rejected |
| C. Supabase / Firebase | Less code, but the app expects its own REST API, so the app would need rewriting, and complex booking rules are awkward there. | Rejected |

## 4. Constraints

- **The app is the contract.** The source of truth is `app/lib/services/*_api.dart` and `app/lib/models/*.dart`.
- The app talks plain JSON over HTTP on port 3000 (`ApiConfig`). Release builds will need HTTPS later (step 2).
- **Errors** are always `{ "error": string, "code": string, "details"?: object }`. Error codes the app reacts to:
  - `OTP_INVALID`, `OTP_MAX_ATTEMPTS`, `OTP_EXPIRED`, `OTP_NONE`, `OTP_COOLDOWN`
  - `BUSINESS_EXISTS`, `SLOT_TAKEN`, `SLOT_UNAVAILABLE`
  - `VALIDATION_ERROR`, with per-field messages in `details`
- **Status casing quirk (must be kept):** customer booking endpoints return lowercase statuses (`pending`, `confirmed`, `completed`, `cancelled`, `upcoming`). Provider and admin endpoints return uppercase (`PENDING`, `CONFIRMED`, `IN_PROGRESS`, `COMPLETED`, `CANCELLED`, `NO_SHOW`).
- **Optional fields:** the old server rejected explicit `null` on optional strings; the app works around that. The new server accepts both missing and `null` for optional fields, which is safer for the app.
- **Days of the week** are `0` = Sunday through `6` = Saturday. Times of day are `"HH:mm"` strings; dates are `"YYYY-MM-DD"`.
- **Phones** are E.164 Ethiopian numbers, `+2519XXXXXXXX` or `+2517XXXXXXXX`.
- **OTP** is 6 digits. The app enforces a 30-second resend cooldown.
- **The app does not refresh tokens yet** (fixed in step 2). Until then, access tokens must last long enough not to break the app; see §7.
- **Time zone:** Ethiopia is UTC+3 all year (`Africa/Addis_Ababa`). The app sends and expects ISO-8601 UTC timestamps.
- Dev machine: Node 26 (LTS), pnpm, PostgreSQL 18, Docker.

## 5. Tech stack and engineering toolchain

| Concern | Tool | Why |
|---|---|---|
| Language | TypeScript, `strict` mode | Catches whole classes of bugs before running |
| Runtime | Node.js 26 LTS (pinned in `.nvmrc`) | Matches this PC, long-term support |
| Package manager | pnpm (lockfile committed) | Fast, reproducible installs |
| Web framework | Fastify 5 | Fast, schema-first, built-in request logging |
| Validation | Zod, wired into Fastify with `fastify-type-provider-zod` | One schema checks input, types the code and generates API docs |
| Database | PostgreSQL 18 | Reliable, and handles booking overlaps natively (§8.4) |
| Database access | Drizzle ORM + Drizzle Kit migrations | Typed queries that stay close to real SQL; every schema change is a versioned migration file |
| API docs | OpenAPI generated from the Zod schemas, Swagger UI at `/docs` in development | The contract is always visible and up to date |
| Logging | pino (Fastify's logger), JSON logs, a request ID on every line, phone numbers masked | Find out why something failed for a user |
| Security | `@fastify/helmet`, `@fastify/cors`, `@fastify/rate-limit`, `argon2`/SHA-256 hashing, JWT via `jose` | Standard hardening |
| Config | Environment variables validated with Zod at startup; `.env.example` committed, `.env` ignored | The server refuses to start with bad config |
| Tests | Vitest, plus Fastify's `inject` for HTTP tests | Fast, TypeScript-native |
| Test database | A real PostgreSQL via Testcontainers (Docker) | Tests run against the same database as production, not mocks |
| Coverage | Vitest coverage (v8). Target: at least 90% on booking, slot and auth logic | Proves the risky code is exercised |
| Contract tests | JSON fixtures shaped exactly like the app's parsers expect, checked in tests | Catches any change that would break the app |
| Lint and format | ESLint (`typescript-eslint`, strict) + Prettier | One code style, common bugs flagged |
| Git hooks | Husky + lint-staged (format and lint on commit), commitlint (Conventional Commits) | Bad code and messy messages can't be committed |
| Secret scanning | gitleaks in the pre-commit hook and in CI | Keys never reach GitHub |
| CI | GitHub Actions: install → lint → typecheck → test (with Postgres) → build → Docker build. Also runs `flutter analyze` on the app | Every push is checked automatically |
| Dependency updates | Dependabot (npm, GitHub Actions, Docker) | Security patches arrive as pull requests |
| Code scanning | GitHub CodeQL | Finds security bugs automatically |
| Containers | Multi-stage `Dockerfile` (small, non-root image) + `docker-compose.yml` (API + Postgres) | Runs the same on any machine and on the future server |
| Health | `GET /health` (process up) and `GET /health/ready` (database reachable); graceful shutdown | Required by any hosting platform |
| Decisions | Architecture Decision Records in `docs/adr/` | Why each choice was made stays on record |
| Editor | `.editorconfig`, VS Code recommended extensions | Same setup for anyone who joins |
| Error tracking | Sentry, wired in but switched off until an account and DSN exist | Ready for real users without code changes |

## 6. Code structure

```
backend/
├── src/
│   ├── app.ts                 # builds the Fastify app (used by server and tests)
│   ├── server.ts              # starts listening, graceful shutdown
│   ├── config.ts              # env validation
│   ├── db/
│   │   ├── schema.ts          # Drizzle tables
│   │   ├── client.ts
│   │   └── seed.ts            # categories + demo data for development
│   ├── lib/                   # errors, auth guards, time zone + slot math, phone, pagination
│   └── modules/
│       ├── auth/              # routes.ts, service.ts, schemas.ts, *.test.ts
│       ├── categories/
│       ├── providers/         # public listing + detail + availability
│       ├── provider-me/       # provider's own business, services, hours, bookings
│       ├── bookings/          # customer bookings
│       ├── notifications/
│       └── admin/
├── drizzle/                   # generated migration files (committed)
├── scripts/                   # create-admin CLI
├── test/                      # shared test setup, factories, contract fixtures
├── Dockerfile
├── docker-compose.yml
└── .env.example
```

Each module splits **routes** (HTTP and validation only), **service** (business rules, no HTTP), and **schemas** (Zod). Business rules are unit-tested on their own; routes are tested over HTTP against a real database.

## 7. Authentication

**OTP flow**
1. `POST /auth/otp/send { phone }`
   - Validates the phone and creates a 6-digit code using a cryptographically secure random generator.
   - Stores only a **hash** of the code, with a 5-minute expiry.
   - Returns `{ delivery: "mock" | "sms" }`.
   - Limits: one code per phone every 30 s (`OTP_COOLDOWN`, with the seconds left in `details`), at most 5 codes per phone per hour, and an IP rate limit.
2. `POST /auth/otp/verify { phone, code }`
   - Checks the code in constant time. Wrong codes count up; after 5 the code dies (`OTP_MAX_ATTEMPTS`). Expired gives `OTP_EXPIRED`; no code gives `OTP_NONE`; wrong gives `OTP_INVALID`.
   - **Existing user:** returns `{ user, tokens }`.
   - **New phone:** creates a user with no role chosen yet and returns `user.isNewUser: true` plus tokens that are only allowed to call `/auth/complete-profile`.
3. `POST /auth/complete-profile { phone, accountType, name, photoUrl? }`
   - Requires the token from step 2, and `phone` must match it.
   - `accountType` may be `CUSTOMER` or `PROVIDER`. **`ADMIN` is always refused.**
   - Returns full `{ user, tokens }`.
4. `POST /auth/refresh { refreshToken }` (new; the app will use it from step 2)
   - Rotates refresh tokens: each one works once.
   - Reusing an old one revokes the whole session family, which detects theft.
5. `POST /auth/logout { refreshToken }` revokes it. It is idempotent.

**Tokens**
- **Access token:** a JWT (HS256) holding the user ID, role and token version.
- **Refresh token:** a random opaque string, stored hashed.
- **Lifetimes:** while the app can't refresh, the access token lasts **30 days** (set in config). After step 2 ships, it drops to **15 minutes** with a 60-day refresh. Changing it is a config change, not a code change.
- **Disabled users:** an admin setting a user inactive bumps their token version, so their tokens stop working at once (`403 ACCOUNT_DISABLED`).

**SMS:** a `SmsSender` interface with a `MockSmsSender`, which logs the code in development and returns `delivery: "mock"`. A real Ethiopian SMS provider plugs in later. The server **refuses to start in production with mock SMS**.

**First admin:** `pnpm admin:create --phone +2519… --name "…"`, run on the server. There is no API path to admin.

**Authorization:** every route declares its allowed roles. Provider routes always find the business from the token, never from an ID in the request. Customers only ever see their own bookings.

## 8. Data model and booking rules

### 8.1 Tables (summary)

| Table | Key columns |
|---|---|
| `users` | id (UUID), phone (unique), name, photo_url, role (`CUSTOMER`/`PROVIDER`/`ADMIN`, null until profile complete), is_active, token_version, created_at |
| `otp_codes` | phone, code_hash, expires_at, attempts, consumed_at, created_at |
| `refresh_tokens` | id, user_id, token_hash, family_id, expires_at, revoked_at, replaced_by |
| `categories` | id (slug, e.g. `barber`), name, name_am, icon_name, is_active, sort_order |
| `businesses` | id, owner_id (unique), name, category_id, phone, location, full_address, description, logo_url, cover_url, gallery (text[]), open_time, close_time, status (`PENDING`/`APPROVED`/`REJECTED`/`SUSPENDED`), instant_booking, accepting_bookings, rating_avg, rating_count, created_at |
| `services` | id, business_id, name, description, duration_mins, price_santim (integer), is_active, deleted_at |
| `working_hours` | business_id, day_of_week (0–6), open_time, close_time, break_start, break_end |
| `days_off` | business_id, date, reason |
| `bookings` | id, reference (`BE-XXXXXX`), customer_id, business_id, service_id, starts_at, ends_at, status, price_santim and duration_mins (copied at booking time), notes, cancelled_by, timestamps |
| `notifications` | id, user_id, type, title, body, booking_id, read_at, created_at |
| `notification_prefs` | user_id, in_app_enabled |
| `admin_audit_log` | id, admin_id, action, entity_type, entity_id, created_at |

**Money** is stored as whole santim (1 ETB = 100 santim) to avoid rounding errors, and sent to the app as ETB numbers (`priceETB`).

**History:** services are soft-deleted, so old bookings still show their name. A booking copies its price and duration at booking time, so later edits don't rewrite history.

### 8.2 Time slots (`GET /providers/:id/availability?serviceId&days`)
- All slot math happens in `Africa/Addis_Ababa` time. Responses are UTC ISO-8601.
- For each day (`days` defaults to 14, maximum 60):
  - **Closed** if the business has no working hours that weekday, or the date is a day off: `isOpen: false`, `slots: []`.
  - Otherwise, candidate start times run every **30 minutes** from open time. A slot is valid only if the whole service fits before closing and doesn't overlap the break.
  - A slot is `available: false` if it's in the past or less than **60 minutes from now**, or if it overlaps an active booking (`PENDING`, `CONFIRMED` or `IN_PROGRESS`).
- A business that is paused (`accepting_bookings = false`) shows every day as closed. New businesses (`PENDING`) are shown and bookable right away; `SUSPENDED` and `REJECTED` businesses show as closed (see §15).

### 8.3 Booking lifecycle

| From | To | Who | Rule |
|---|---|---|---|
| (new) | `CONFIRMED` | customer | Instant booking is on |
| (new) | `PENDING` | customer | Instant booking is off |
| `PENDING` | `CONFIRMED` | provider | Accept |
| `PENDING` | `CANCELLED` | provider | Decline. The customer gets `BOOKING_DECLINED` |
| `PENDING`/`CONFIRMED` | `CANCELLED` | customer | Any time before start |
| `PENDING`/`CONFIRMED` | (new time) | customer | Reschedule before start. The new slot must be free. It returns to `PENDING` unless instant booking is on. The provider gets `BOOKING_RESCHEDULED` |
| `CONFIRMED` | `IN_PROGRESS` | provider | From 15 minutes before start |
| `CONFIRMED`/`IN_PROGRESS` | `COMPLETED` | provider | Only after start time |
| `CONFIRMED` | `NO_SHOW` | provider | Only after start time |
| `CONFIRMED` | `CANCELLED` | provider | Before start |

- Any other change is refused with `409 INVALID_STATUS_TRANSITION`.
- Customers can't book themselves; a provider booking their own business is refused.
- Bookings can be made up to **60 days** ahead.

**Customer status mapping** (lowercase, so the app's buttons behave correctly):

| Internal | Customer sees |
|---|---|
| `PENDING` | `pending` |
| `CONFIRMED`, `IN_PROGRESS` | `confirmed` |
| `COMPLETED` | `completed` |
| `CANCELLED`, `NO_SHOW` | `cancelled` |

### 8.4 No double bookings, guaranteed by the database
PostgreSQL enforces this with an **exclusion constraint** (`btree_gist`): no two bookings for the same business whose time ranges overlap while either is `PENDING`, `CONFIRMED` or `IN_PROGRESS`. Even two requests at the same millisecond can't both succeed; the loser gets `409 SLOT_TAKEN`. A slot that is valid but outside hours, in the past, or on a day off gives `409 SLOT_UNAVAILABLE`. Each provider is treated as serving one customer at a time (capacity 1); staff and capacity come later.

### 8.5 Notifications
In-app only for now. They're created in the same transaction as the booking change:

| Event | Who is notified |
|---|---|
| `BOOKING_REQUESTED` | provider |
| `BOOKING_CONFIRMED` | customer |
| `BOOKING_DECLINED` | customer |
| `BOOKING_CANCELLED` | the other side |
| `BOOKING_RESCHEDULED` | provider |

If a user turns notifications off, none are created for them. The list is paged and newest first, with `unreadCount`.

### 8.6 Provider listing
- Search: `q` matches business or service name, case-insensitive. Filters: `category`, `location`. Sort: `recent`, `rating`, `price`. Paging uses `limit` (max 50) and `offset`. Returns `{ providers, total }`.
- `startingPriceETB` is the cheapest active service.
- `rating` and `reviewCount` are 0 until reviews are built in step 4.

## 9. Endpoints

All 37 routes the app calls (my earlier count of 33 was too low), plus `/auth/refresh` and the health checks. Each one gets contract tests that check the exact response shape the app parses.

- **Auth (5):** `POST /auth/otp/send`, `POST /auth/otp/verify`, `POST /auth/complete-profile`, `POST /auth/refresh` (new), `POST /auth/logout`
- **Public (4):** `GET /categories`, `GET /providers`, `GET /providers/:id` (detail plus `services`), `GET /providers/:id/availability`
- **Customer (3):** `POST /bookings`, `GET /me/bookings`, `PATCH /me/bookings/:id` (cancel or reschedule)
- **Notifications (5):** `GET /me/notifications`, `PATCH /me/notifications/:id/read`, `PATCH /me/notifications/read-all`, `GET` and `PUT /me/notifications/preferences`
- **Provider (11):** `GET`/`POST`/`PATCH /providers/me`, `GET`/`POST /providers/me/services`, `PATCH`/`DELETE /providers/me/services/:id`, `GET`/`PUT /providers/me/availability`, `GET /providers/me/bookings` (filters `status`, `from`, `to`), `PATCH /providers/me/bookings/:id`
- **Admin (10):** `GET /admin/overview`, `GET /admin/reports`, `GET /admin/users`, `PATCH /admin/users/:id/status`, `GET /admin/businesses`, `PATCH /admin/businesses/:id/status`, `GET /admin/bookings`, `GET`/`POST /admin/categories`, `PATCH /admin/categories/:id`
  - Every admin change writes to `admin_audit_log`. That log is the `recentActivity` the admin screens show.
  - `totalRevenueETB` is the sum of `COMPLETED` bookings.
- **Ops:** `GET /health`, `GET /health/ready`, `/docs` (development only)

Route order matters: `/providers/me` must be matched before `/providers/:id`.

## 10. Speed and reliability
- Indexes on every lookup path: phone, business owner, bookings by business and time, bookings by customer, notifications by user and read state.
- Lists are paged with a hard upper limit. Responses are gzip-compressed.
- Target: p95 under 200 ms on a small server for normal endpoints.
- Every write that touches more than one table runs in a transaction.
- Request body size is limited. Timeouts are set.

## 11. Testing strategy
- **Unit tests:** slot generation (break edges, closing edges, day off, past slots, time zone at midnight), the status transition table, phone normalization, OTP hashing and expiry.
- **Integration tests:** every endpoint over HTTP against real PostgreSQL in Docker: success, validation errors, auth failures (no token, wrong role, someone else's data), and every rule in §8.
- **Concurrency test:** fire many simultaneous bookings at one slot; exactly one succeeds.
- **Contract tests:** each response is checked against fixtures shaped like the app's `fromApi` parsers.
- CI fails if any test fails or coverage drops below target.
- **Finally:** a manual run of the real app against the server (needs the Android SDK or an emulator; tracked as the last piece of step 1).

## 12. How work flows
- Each piece is built on its own short branch with small Conventional Commit messages, pushed after every commit, and merged into `main` through a pull request once CI passes. Commits are authored as the owner (`jhonasfaw2-creator`, GitHub no-reply email).
- **Build order inside step 1:**
  1. **Foundation:** tooling, CI, Docker, config, database connection, error format, health checks, first migration.
  2. **Auth:** OTP, tokens, complete-profile, refresh, logout, the create-admin script.
  3. **Categories and providers:** seed categories, public listing and detail, provider onboarding (business, services, hours, days off).
  4. **Availability and bookings:** slot engine, booking create, cancel and reschedule, provider status changes, notifications.
  5. **Admin:** all admin routes and the audit log.
  6. **End-to-end check** with the real app.
- Each piece ends with green CI, an updated `docs/ROADMAP.md`, and a short summary to the owner.

## 13. Left to the builder
Exact column types and index names, internal function names, log message wording, test file layout within each module, and the demo seed data content.

## 14. Calls made by Claude (please check)
1. Slots every 30 minutes, booking at least 60 minutes ahead and at most 60 days ahead.
2. Customers can cancel free of charge any time before the start, since there are no payments yet.
3. A reschedule goes back to `PENDING` unless instant booking is on.
4. `IN_PROGRESS` shows to customers as `confirmed`, and `NO_SHOW` as `cancelled`.
5. Access tokens last 30 days until the app learns to refresh (step 2), then 15 minutes.
6. One customer at a time per provider (no staff or capacity yet).
7. A pull request per piece, merged once CI passes.

## 15. Decision: new businesses appear right away
Owner's decision (2026-12-08): **a new business is listed and bookable as soon as it's created**, with no admin approval and no paperwork. Many Ethiopian startups and small providers can't yet afford a trade license or tax registration, and the goal is to bring every provider online.

- `PENDING` (new) and `APPROVED` businesses are listed and bookable. Only `APPROVED` ones get the "Verified" badge (`isVerified: true`).
- `SUSPENDED` and `REJECTED` businesses are hidden from listings and can't be booked. That's the admin's tool against fake or abusive listings.
- Verification stays optional. A trade license number or other proof can be added later to earn the badge, never to be allowed in.
- In public listings, `recent` sorts approved businesses first among equals, so verified providers get a small boost without blocking new ones.
