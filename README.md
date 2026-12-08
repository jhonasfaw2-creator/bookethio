# BookEthio

A booking app for Ethiopian service businesses (barbers, salons, clinics, repair shops and more). Customers find a provider and book a time. Providers manage their services, hours and bookings. Admins look after the platform. Built with Flutter for iOS and Android.

Any business can join right away. No trade license or paperwork is needed to be listed; verification is an optional badge.

## Project layout

| Folder | What's in it |
|---|---|
| `app/` | Flutter app: customer, provider and admin sides |
| `backend/` | API server: TypeScript, Fastify, PostgreSQL (being rebuilt in step 1) |
| `docs/ROADMAP.md` | Full list of known issues and missing features |
| `docs/superpowers/specs/` | Approved designs |
| `docs/superpowers/plans/` | Step-by-step build plans |
| `docs/adr/` | Architecture decision records: why each big choice was made |

## Progress

**Overall: 15% of the roadmap to launch**

```
[███░░░░░░░░░░░░░░░░░]  15%
```

| # | Step | Weight | Status |
|---|---|---|---|
| 0 | Recover the app, back up to git and GitHub | 2% | ✅ Done |
| 1 | Rebuild the backend: tooling, login, providers, bookings, admin, end-to-end test | 35% | 🟡 Pieces 1–2/5 done (foundation, login) · next: categories & providers |
| 2 | Fix login expiry, HTTPS, server address on real phones | 5% | ⏳ |
| 3 | Real provider calendar (working hours, breaks, days off) | 5% | ⏳ |
| 4 | Reviews, edit profile, photo uploads | 8% | ⏳ |
| 5 | Finish every "coming soon" button | 8% | ⏳ |
| 6 | Amharic on every screen | 5% | ⏳ |
| 7 | Payments (Telebirr, Chapa), real SMS, push notifications | 12% | ⏳ |
| 8 | Full UI/UX redesign (Duolingo, Airbnb, Apple level) | 12% | ⏳ After the app works end to end |
| 9 | Hosting and App Store / Play Store release | 8% | ⏳ |

Each step's weight is a rough share of the total work. A step only counts once it's finished and tested.

## Done so far

- **2026-12-08: app recovered.** The original folder was lost in a PC format. All 75 Dart source files were recovered from the debug build installed on a phone, comments included. `flutter analyze`: 0 errors.
- **2026-12-08: backed up** to a private GitHub repo.
- **2026-12-08: backend design approved** ([design doc](docs/superpowers/specs/2026-12-08-backend-design.md)). Key decisions:
  - TypeScript + Fastify + Zod + Drizzle + PostgreSQL
  - Phone + OTP login
  - The database guarantees no double bookings
  - Times in Addis Ababa time
  - New businesses listed right away
- **2026-12-08: backend piece 1/5, foundation, done.** An empty but production-ready server:
  - strict TypeScript, ESLint and Prettier
  - commit checks for formatting, commit messages and leaked secrets
  - settings checked at startup
  - the app's exact error format, request IDs, and logs that hide tokens, codes and phone numbers
  - PostgreSQL 18 with migrations, and health checks
  - tests against a real database (30 tests, 96% line coverage)
  - Docker
  - GitHub checks on every pull request, CodeQL and Dependabot

  See [backend/README.md](backend/README.md) to run it.
- **2026-12-08: backend piece 2/5, login, done.** The app's whole sign-in flow works against the new server:
  - phone + 6-digit code (5-minute life, 30-second resend, 5 per hour, 5 wrong guesses max)
  - choose Customer or Provider, then profile; roles are decided by the server, and nobody can make themselves admin
  - sessions that renew and detect stolen tokens; logout
  - a login check that every later feature uses
  - `pnpm admin:create` for the first admin
  - 106 tests, with login code at 97% coverage

## What the app already has (screens built, needs the backend)

- **Customer:** browse categories, search providers, provider profiles, book a time, my bookings (cancel or reschedule), notifications, English and Amharic
- **Provider:** onboarding, business profile, services, weekly hours and days off, accept or decline bookings, instant booking
- **Admin:** overview, reports, users, businesses, verification, categories, bookings

## What's left

See [docs/ROADMAP.md](docs/ROADMAP.md) for the full list. Biggest items:
- The backend (lost, being rebuilt)
- Provider calendar on real data
- Reviews
- Photo uploads
- Payments
- Real SMS
- Push notifications
- Amharic on every screen
- The UI/UX redesign
- Store release
