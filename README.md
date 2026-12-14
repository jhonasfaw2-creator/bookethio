# BOTA

A booking app for service businesses in Ethiopia: barbers, salons, clinics, gyms, repair shops. Customers find a business, pick a time and pay a small deposit that confirms the booking. Businesses manage their services, hours and bookings, and keep the deposit when someone doesn't show up. Admins run the platform.

Any business can join and is listed right away. No trade license is needed; verification is an optional badge.

"BOTA" is a working name. The store app ID (`com.example.ethio_booking`) changes once the final name is chosen.

## Status

**About 91% of the work to launch.** All the app and server work is done; what's left is hosting, accounts and the iPhone build. Deadline: submit to the App Store and Google Play by 2026-12-23.

```
[██████████████████░░]  91%
```

| Phase | Work | Status |
|---|---|---|
| Rebuild | App recovered after data loss; backend rebuilt (login, providers, bookings, admin); app connected | ✅ |
| 0 | Request expiry, "declined" status, background jobs, fair rating order, one place for opening hours | ✅ 2026-12-09 |
| 1 | Chair count, browsing without an account, reminders, cancellation policy, push notifications | ✅ 2026-12-11 |
| 2 | Deposits through Chapa (BOTA keeps 10%), refunds, no-show disputes, payments admin | ✅ 2026-12-11 |
| 3 | Share links and QR codes, real SMS (AfroMessage) | ✅ 2026-12-11 |
| 4 | Hosting, UI/UX from scratch, iOS build, store submission | ⏳ App and store listing done; hosting, screenshots, accounts and iOS build left (list below) |
| 5 | After launch: referrals, staff, reports | ⏳ |

### Left before launch

| Work | Status |
|---|---|
| Redesign: Home, booking, Bookings, business side, first launch, sign-in, You and settings, service sheet, payout | ✅ |
| Fixes from the owner's phone run, push, Search, calendar, call, notifications list, payout page, cancel reasons, locations, motion | ✅ (push still to check on the A06's network) |
| Locations: GPS pin or pasted Google Maps link, Directions to the pin, Near me, distance ✅; a map to drag the pin | after launch (needs a Google Maps key) |
| Groups, home visits and gifts (to stand out) | ✅ 2026-12-14 |
| Book from the QR code on the web, no app needed | ✅ 2026-12-14 |
| Owner's last pass: Business tab groups, clear premium services, both photos required, "I have a business" on welcome and Home, branded launch screen, Airbnb-style settings, SMS code autofill | ✅ 2026-12-14 |
| iPhone check without a Mac: Codemagic build + Appetize (free), then TestFlight with the Apple account | ⏳ |
| Report a review (Apple 1.2), store-reviewer sign-in, rate limits fixed for hosting | ✅ |
| Admin screens: BOTA headers ✅; bodies still the old look (team only) | optional |
| Hosting: server, database, photos, domain, HTTPS, backups | ⏳ not started |
| Live Chapa key (telebirr, CBE and real bank accounts appear) | ⏳ needs hosting |
| AfroMessage out of beta, "BOTA" sender name | ⏳ needs business license |
| Final name and app ID (`com.example` is refused by Google Play) | ⏳ |
| Store listings: text, icons, feature graphic, data safety, reviewer sign-in ✅; screenshots to take on the phone | ⏳ |
| Privacy policy and terms rewritten ✅; online with the support email | ⏳ needs hosting |
| Google Play account (personal needs 12 testers for 14 days) | ❓ owner deciding |
| iOS build on a Mac and App Store submission | ⏳ not started |

Postponed: Amharic on every screen (the app launches in English), and paying through telebirr without Chapa (needs merchant credentials).

What was built and when: [docs/CHANGELOG.md](docs/CHANGELOG.md). What's left: [docs/ROADMAP.md](docs/ROADMAP.md).

## How it works

```
Flutter app (customer / provider / admin)
        │  HTTPS + JSON
        ▼
Fastify API (Node.js, TypeScript) ── background jobs in the same process
        │
        ├── PostgreSQL 18
        ├── Chapa: deposit checkout, 90/10 split, refunds
        ├── AfroMessage or GeezSMS: login codes, reminders
        └── Firebase Cloud Messaging: push
```

The full picture, with the modules, database tables, jobs and main flows, is in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Repository

| Path | Contents |
|---|---|
| [`app/`](app/) | Flutter app. Setup: [app/README.md](app/README.md) |
| [`backend/`](backend/) | API server and database. Setup and API reference: [backend/README.md](backend/README.md) |
| [`docs/`](docs/) | Project documents (listed below) |
| `.github/workflows/` | CI on every pull request, and CodeQL |
| `.husky/`, `commitlint.config.js`, `.gitleaks.toml` | Commit hooks: message format and secret scanning |

## Getting started

Tools: Node.js 26, pnpm 12, Flutter 3.50, Docker.

```bash
pnpm install                          # commit hooks

cd backend
cp .env.example .env                  # set JWT_SECRET and POSTGRES_PASSWORD
docker compose up -d --build          # PostgreSQL + API on http://localhost:3000

cd ../app
flutter pub get
flutter run --dart-define=API_URL=http://localhost:3000
```

For a phone over USB, run `adb reverse tcp:3000 tcp:3000` first. The login code is printed in the API log until an SMS provider is set.

Tests:

```bash
cd backend && pnpm test               # 556 tests, real PostgreSQL in Docker
cd app && flutter test                # 220 tests
```

## Documents

| Document | What it covers |
|---|---|
| [ARCHITECTURE.md](docs/ARCHITECTURE.md) | Components, modules, database, jobs, flows, configuration |
| [ENGINEERING-PRINCIPLES.md](docs/ENGINEERING-PRINCIPLES.md) | Every engineering decision (1–30) and the public source it follows |
| [adr/](docs/adr/) | Decision records: backend stack, money in santim, Addis Ababa time |
| [ROADMAP.md](docs/ROADMAP.md) | Remaining work, postponed items, after launch |
| [CHANGELOG.md](docs/CHANGELOG.md) | What was built and tested, by date |
| [BUSINESS-PLAN.md](docs/BUSINESS-PLAN.md) | Costs, testers, value for each side, marketing, risks |
| [MARKET.md](docs/MARKET.md) | Competitors in Ethiopia |
| [BOTA-REVIEW.md](docs/BOTA-REVIEW.md) | The 2026-12-09 review of the product spec against the code (kept as a record) |

## Working rules

- Work on a branch. Commit messages follow Conventional Commits; the hooks check them and scan for secrets.
- Keys and passwords go only in `backend/.env`, which git ignores. Never commit them or paste them anywhere.
- Files kept out of git: `backend/firebase-key.json` and `app/android/app/google-services.json`. Download them again from the Firebase project on a new machine.
- Every API error is `{ error, code, details? }`, and the app parses exactly what the server sends.
- New behaviour comes with tests. CI must pass before merging.
