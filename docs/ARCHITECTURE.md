# Architecture

How BOTA is put together as of 2026-12-11. The reasons behind each choice are in [ENGINEERING-PRINCIPLES.md](ENGINEERING-PRINCIPLES.md) (numbered decisions) and [adr/](adr/).

## Overview

```mermaid
flowchart LR
  subgraph Phone["Flutter app (Android, iOS, web for testing)"]
    C[Customer side]
    P[Provider side]
    A[Admin side]
  end

  subgraph Server["API server (Node.js, Fastify)"]
    API[HTTP routes]
    JOBS[Background jobs<br/>every 60 s / 5 s]
  end

  DB[(PostgreSQL 18)]
  DISK[(Photo files<br/>/uploads)]
  CHAPA[Chapa API v2<br/>deposits, splits, refunds]
  SMS[AfroMessage or GeezSMS<br/>login codes, reminders]
  FCM[Firebase Cloud Messaging<br/>push]
  WEB[Browser<br/>share page /b/:slug]

  C & P & A -- HTTPS, JSON, Bearer token --> API
  WEB --> API
  API --> DB
  JOBS --> DB
  API --> DISK
  API -- checkout, verify --> CHAPA
  CHAPA -- signed webhook --> API
  JOBS -- refunds, payment checks --> CHAPA
  API -- OTP --> SMS
  JOBS -- reminders --> SMS
  JOBS -- push outbox --> FCM
  FCM --> Phone
```

There is one server process and one database. The server answers the app and also runs the background jobs on a timer, so there is no separate worker or queue service. Everything that must happen "later" (refunds, pushes, reminders) is a row in PostgreSQL that a job picks up, so nothing is lost on a restart.

Today the server runs on a developer machine in Docker and is reached through a Cloudflare tunnel. Hosting is Phase 4.

## Repository layout

```
app/                     Flutter app (package ethio_booking)
  lib/
    main.dart            starts the app
    config/              server address (API_URL), support email
    design_system/       colours, type, motion, theme
    models/              data classes parsed from the API, plus pure rules
    services/            HTTP client, sign-in, session storage, push, links
    screens/             customer screens, provider_*.dart, admin/, auth/
    widgets/             shared pieces of screens
  test/                  widget and unit tests
  android/ ios/ web/     platform projects

backend/                 API server
  src/
    app.ts               builds the Fastify app (used by the server and the tests)
    server.ts            starts it, wires SMS, payments and push, starts the jobs
    config.ts            every setting, checked at startup with Zod
    db/                  schema.ts (all tables), connection, migration runner
    jobs/scheduler.ts    runs each job on a timer, one run at a time
    lib/                 shared code: errors, auth, money, phone, SMS, payments, photos
    modules/<area>/      routes + service + schemas + tests for one area
    cli/                 create-admin, seed-demo, prune-idempotency
  drizzle/               SQL migrations, never edited after merge
  legal/                 privacy policy, terms, delete-account page (served at /legal/*)
  test/                  shared test setup (real PostgreSQL in Docker)

docs/                    this file and the other project documents
.github/workflows/        CI (format, lint, types, tests, build, Docker) and CodeQL
.husky/                  commit hooks: commitlint, lint-staged, gitleaks
```

## The app

One Flutter app holds three sides. Which one opens depends on the signed-in user's role:

| Side | Entry | What it does |
|---|---|---|
| Customer | `screens/root_shell.dart` | Browse without an account, book, pay the deposit, manage bookings, review, dispute a no-show |
| Provider | `screens/provider_root_shell.dart` | Business setup, services, hours and days off, bookings, calendar, deposits and payout account, share link and QR |
| Admin | `screens/admin/admin_root_shell.dart` | Users, businesses, categories, bookings, reports, payments (refunds, disputes, payouts) |

- **Server address** comes from `--dart-define=API_URL=...` (`lib/config/api_config.dart`).
- **Sign-in** (`services/sign_in.dart`, `auth_service.dart`) is phone + one-time code. Tokens are kept in secure storage (`session_storage.dart`). `api_client.dart` refreshes an expired access token once and shares that refresh across requests that fail together.
- **Bookings** send an `Idempotency-Key` (`services/idempotency_key.dart`), so a retry on a bad connection never books twice.
- **Push** (`services/push_service.dart`) registers the phone's Firebase Installation ID after sign-in and removes it before sign-out.
- **Share links**: `bota://b/<slug>` opens the app on a business (`root_shell.dart`, package `app_links`).
- **Business rules the app shows** (when a no-show can be marked, what a cancel does to the deposit) mirror the server in `models/provider_booking_rules.dart` and `models/booking_models.dart`. The server is still the one that decides.

## The server

Each folder in `backend/src/modules/` is one area. A module has `routes.ts` (HTTP and validation with Zod), one or more `*.service.ts` files (the rules, written against the database), `schemas.ts`, and tests next to the code.

| Module | Routes | Responsibility |
|---|---|---|
| `auth` | `/auth/*` | OTP send and verify, profile completion, token refresh with reuse detection, logout, account deletion |
| `categories` | `/categories` | Active categories (English and Amharic names) |
| `providers` | `/providers`, `/providers/me/*` | Public search and business pages; a provider's own business, services, hours, days off |
| `bookings` | `/bookings`, `/me/bookings`, `/providers/me/bookings` | Free slots, booking, cancel, move, provider actions, request expiry, reminders |
| `payments` | `/me/bookings/:id/pay`, `/payments/*` | Deposits, Chapa checkout and webhook, refunds, no-show disputes |
| `reviews` | `/bookings/:id/review`, `/providers/:id/reviews` | One review per completed booking, one public reply |
| `photos` | `/me/photo`, `/providers/me/cover`, `/providers/me/gallery`, `/uploads/:key` | Upload, re-encode to WebP, strip metadata, serve |
| `notifications` | `/me/notifications/*` | In-app notifications, preferences, push outbox |
| `devices` | `/me/devices` | Push device registration |
| `share` | `/b/:slug`, `/.well-known/assetlinks.json` | Public business web page with preview tags; Android App Links |
| `admin` | `/admin/*` | Users, businesses, categories, bookings, overview, reports, payments; every action written to the audit log |
| `legal` | `/legal/:doc` | Privacy policy, terms, delete-account page |
| `health` | `/health`, `/health/ready` | Liveness, and readiness including the database |

The full route list with request and error details is in [backend/README.md](../backend/README.md). In development, OpenAPI docs are served at `/docs`.

### Shared code in `backend/src/lib/`

| File or folder | Purpose |
|---|---|
| `errors.ts`, `error-handler.ts` | Every error is `{ error, code, details? }`; upstream failures are logged with their cause |
| `auth/` | JWT access tokens, hashed refresh tokens, `requireAuth` guard with roles |
| `money.ts` | Money is integer santim everywhere (ADR 0002) |
| `clock-time.ts` | All times in Africa/Addis_Ababa (ADR 0003) |
| `idempotency.ts` | Stores the first response per `Idempotency-Key` for 24 hours |
| `phone.ts`, `logger.ts` | Ethiopian phone parsing; logs that mask phones, tokens and codes |
| `sms.ts`, `sms-providers.ts` | Mock sender for development; AfroMessage and GeezSMS senders |
| `payments/` | Gateway interface, Chapa v2 client, mock gateway for tests and local runs |
| `photos/` | Image processing (sharp) and the disk store |
| `push.ts` | FCM HTTP v1 sender |

### Database

PostgreSQL 18 with Drizzle. All tables are defined in `backend/src/db/schema.ts`; migrations are generated from it into `backend/drizzle/` and run at startup in Docker.

| Group | Tables |
|---|---|
| Accounts | `users`, `otp_codes`, `refresh_tokens`, `device_tokens`, `notification_prefs` |
| Catalogue | `categories`, `businesses`, `services`, `working_hours`, `days_off` |
| Bookings | `bookings`, `reviews`, `idempotency_keys` |
| Money | `payments`, `refunds`, `no_show_disputes`, `business_payouts` |
| Messages and audit | `notifications`, `admin_audit_log` |

Rules the database enforces itself, so no code path can break them:

- **No double booking.** An exclusion constraint on `bookings` refuses overlapping times per business and chair, for every status that holds a slot (`AWAITING_PAYMENT`, `PENDING`, `CONFIRMED`, `IN_PROGRESS`).
- **The audit log is append-only.** A trigger refuses `UPDATE` and `DELETE` on `admin_audit_log`.
- **One dispute per booking**, one review per booking, one refund per payment.

### Background jobs

Started in `backend/src/server.ts` and run by `jobs/scheduler.ts`, which never starts a job while its previous run is still going. Jobs that call outside services (push, payments, refunds) lock the rows they work on (`FOR UPDATE SKIP LOCKED`), and every job only changes rows still in the state it expects, so a restart or a second server does not repeat work.

| Job | Every | What it does |
|---|---|---|
| `send-pushes` | 5 s | Sends notifications not yet pushed to FCM (only when an FCM key is set) |
| `expire-requests` | 60 s | Marks booking requests nobody answered within 24 h as `EXPIRED` |
| `send-reminders` | 60 s | In-app and SMS reminders 24 h and 2 h before a booking |
| `check-payments` | 60 s | Asks Chapa about checkouts that have not reported back |
| `release-unpaid` | 60 s | Frees slots whose deposit was not paid within 15 minutes |
| `send-refunds` | 60 s | Sends queued refunds to Chapa, with retries |
| `check-refunds` | 60 s | Follows refunds Chapa is still processing |

## Main flows

**Sign in.** The app sends the phone number to `/auth/otp/send`. The server stores a hashed 6-digit code (5-minute life) and sends it by SMS. If the SMS company refuses, the code is deleted and the app is told to try again (`SMS_UNAVAILABLE`). `/auth/otp/verify` returns an access token and a refresh token (lifetimes set by `ACCESS_TOKEN_TTL` and `REFRESH_TOKEN_TTL`). Each refresh token works once; reusing one ends the whole session.

**Booking with a deposit.**
1. The app loads free slots from `/providers/:id/availability`.
2. `POST /bookings` creates the booking. If the service has a deposit, the status is `AWAITING_PAYMENT` and the slot is held for 15 minutes.
3. `POST /me/bookings/:id/pay` creates a Chapa checkout split at Chapa: 90% to the business's subaccount, 10% to BOTA. Chapa's fee is added on top for the customer.
4. The booking is confirmed by whichever arrives first: Chapa's signed webhook, the return page, or the `check-payments` job. Each one verifies the payment with Chapa's API before confirming, and a repeat changes nothing.
5. Cancel and no-show rules decide whether a refund is queued (decisions 24–26). Refunds are rows in `refunds`, sent by `send-refunds`.

**No-show dispute.** When a business marks a paid booking as a no-show, the customer is told and has 24 hours to dispute it once. An admin refunds the customer or keeps the no-show from the Payments screen. Both sides are told, and the decision goes into the audit log.

**Notifications.** Every notification is a row in `notifications`. The app reads them over HTTP. When push is on, `send-pushes` sends each row once, which makes the table an outbox.

**Share link.** `GET /b/:slug` returns a small HTML page with the business's services, prices and deposits, and Open Graph tags for previews in Telegram and WhatsApp. Its button opens `bota://b/<slug>` in the app.

## Configuration and secrets

All settings are environment variables, read and checked once in `backend/src/config.ts`. The server refuses to start with a missing or bad value, and in production it refuses mock SMS and mock payments. The list with comments is [backend/.env.example](../backend/.env.example).

| Area | Settings |
|---|---|
| Server | `NODE_ENV`, `PORT`, `HOST`, `LOG_LEVEL`, `CORS_ORIGINS`, `PUBLIC_BASE_URL` |
| Database | `DATABASE_URL`, `POSTGRES_PASSWORD` |
| Login | `JWT_SECRET`, `ACCESS_TOKEN_TTL`, `REFRESH_TOKEN_TTL` |
| SMS | `SMS_PROVIDER` (`mock`, `afromessage`, `geezsms`), `AFROMESSAGE_*`, `GEEZSMS_*` |
| Payments | `PAYMENTS_MOCK`, `CHAPA_SECRET_KEY`, `CHAPA_WEBHOOK_SECRET`, `PLATFORM_FEE_PERCENT`, `PAYMENT_HOLD_MINUTES` |
| Push | `FCM_SERVICE_ACCOUNT` |
| Share links | `ANDROID_PACKAGE_NAME`, `ANDROID_CERT_SHA256` |
| Errors | `SENTRY_DSN` |

Secrets live only in `backend/.env`, which git ignores. A gitleaks hook blocks commits that contain keys, and GitGuardian scans every pull request.

## Testing and CI

- **Backend:** Vitest against a real PostgreSQL started by Testcontainers. 540 tests. External services (Chapa, SMS, FCM) are replaced by fakes at their HTTP boundary.
- **App:** `flutter test`, 167 widget and unit tests.
- **CI** (`.github/workflows/ci.yml`) runs on every pull request: format, lint, type check, tests with a coverage threshold, build and Docker image. CodeQL runs separately.
- **Live checks** of payment, dispute, share-link and SMS flows were run by hand on real phones; results are in [CHANGELOG.md](CHANGELOG.md).
