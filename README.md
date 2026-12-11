# BookEthio

A booking app for Ethiopian service businesses (barbers, salons, clinics, repair shops and more). Customers find a provider and book a time. Providers manage their services, hours and bookings. Admins look after the platform. Built with Flutter for iOS and Android.

Any business can join right away. No trade license or paperwork is needed to be listed; verification is an optional badge.

## Project layout

| Folder | What's in it |
|---|---|
| `app/` | Flutter app: customer, provider and admin sides |
| `backend/` | API server: TypeScript, Fastify, PostgreSQL (being rebuilt in step 1) |
| `docs/ROADMAP.md` | Full list of known issues and missing features |
| `docs/BOTA-REVIEW.md` | Review of the BOTA product spec against the code: gaps, disagreements, revised plan |
| `docs/MARKET.md` | Competitors in Ethiopia and how we are different |
| `docs/ENGINEERING-PRINCIPLES.md` | Each engineering decision, and the real platform or open-source reference it follows |
| `docs/BUSINESS-PLAN.md` | Costs, Play Store testers, value for providers and customers, marketing, risks |
| `docs/superpowers/specs/` | Approved designs |
| `docs/superpowers/plans/` | Step-by-step build plans |
| `docs/adr/` | Architecture decision records: why each big choice was made |

## Developer setup

Open this folder (`~/bookethio`) in VS Code. The old recovery folder is only an archive.

| Tool | Version in use | Check |
|---|---|---|
| Node.js | 26 | `node -v` |
| pnpm | 12.23 | `pnpm -v` |
| Flutter | 3.50 (stable) | `flutter --version` |
| Docker | 29 (runs PostgreSQL and the backend tests) | `docker --version` |
| GitHub CLI | 2.106 | `gh --version` |

VS Code extensions (recommended by `.vscode/extensions.json`, installed 2026-12-10): ESLint, Prettier, Vitest (run backend tests from the sidebar), Flutter and Dart.

First run after cloning:
```
pnpm install                       # commit checks (husky, commitlint, lint-staged)
cd backend && pnpm install && pnpm db:migrate && pnpm dev
cd app && flutter pub get && flutter run
```
Tests: `cd backend && pnpm vitest run` · `cd app && flutter test`.

## Progress

**Overall: 79% of the roadmap to launch**

```
[████████████████░░░░]  79%
```

| # | Step | Weight | Status |
|---|---|---|---|
| 0 | Recover the app, back up to git and GitHub | 2% | ✅ Done |
| 1 | Rebuild the backend: tooling, login, providers, bookings, admin, end-to-end test | 35% | ✅ All 5 pieces done · full phone run comes with app wiring |
| 2 | Fix login expiry, HTTPS, server address on real phones | 5% | 🟡 Login expiry and phones done · HTTPS comes with hosting |
| 3 | Real provider calendar (working hours, breaks, days off) | 5% | ✅ Calendar tab shows real bookings; hours, breaks and days off are real |
| 4 | Reviews, edit profile, photo uploads | 8% | ✅ Reviews with replies, profile photo, business cover and gallery |
| 5 | Finish every "coming soon" button | 8% | ✅ Done · every demo message and made-up screen removed |
| 6 | Amharic on every screen | 5% | ⏳ |
| 7 | Deposit payments (Chapa, telebirr), growth features, real SMS, push notifications | 12% | 🟡 Reminders, push, deposits, Chapa and payment admin done · telebirr direct and real SMS left |
| 8 | Full UI/UX redesign (Duolingo, Airbnb, Apple level) | 12% | ⏳ After the app works end to end |
| 9 | Hosting and App Store / Play Store release | 8% | ⏳ |

Each step's weight is a rough share of the total work. A step only counts once it's finished and tested.

**BOTA plan (from [docs/BOTA-REVIEW.md](docs/BOTA-REVIEW.md))**

| Phase | Work | Status |
|---|---|---|
| 0 | Fix gaps in what exists: unanswered requests expire after 24 h, "declined" is its own status, background job timer, fair rating order, opening hours in one place | ✅ Done 2026-12-09 |
| 1 | Chair count ✅, browse without an account ✅, reminders ✅, cancellation policy ✅, push notifications ✅ | ✅ Done 2026-12-11 · push live once the server key is set |
| 2 | Deposits set by each business, paid through Chapa (BOTA keeps 10%) or telebirr, with refunds | ✅ Done 2026-12-11 (server, Chapa, app screens, admin; every rule tried live) · telebirr direct parked until merchant credentials |
| 3 | Share links and QR ✅, real SMS ✅, Amharic (postponed) | ✅ Done 2026-12-11 · AfroMessage needs approval out of beta and the BOTA sender name before launch |
| 4 | UI/UX from scratch, iOS build, store submission | ⏳ |
| 5 | After launch: deposits, group booking, referrals, loyalty | ⏳ |

**Decided 2026-12-10:** name **BOTA** for now (the store app ID waits until the name is final); **chair count** is part of Phase 1. Deadline: still 2026-12-23 unless changed.

**Decided 2026-12-11 (replaces the booking fee):** each business sets a **deposit** (at least 10% and ETB 50) that confirms the booking at once; BOTA keeps **10% of each deposit**; a late cancel or no-show keeps the deposit, an early cancel refunds it; payments through **Chapa API v2** and **telebirr**. See decisions 24–27 in [docs/ENGINEERING-PRINCIPLES.md](docs/ENGINEERING-PRINCIPLES.md).

## Launch plan (decided 2026-12-08)

**Deadline: submit to the App Store and Google Play by 2026-12-23** (15 days: 10 to build, 5 for UI/UX).

**Order of the remaining work (agreed 2026-12-09):**
1. Finish every feature: payments (Chapa), share links and QR codes, promos, Amharic, push notifications.
2. Real SMS.
3. Hosting.
4. **UI/UX from scratch**: not a restyle. New spacing, type, fonts, colours and layouts, designed around how people decide and build habits. The name and icon are chosen in this step.
5. iOS build and store submission on a rented or borrowed Mac.

| Dates | Work |
|---|---|
| Dec 9–12 | Backend pieces 3–5: categories & providers, availability & bookings (with booking-fee payment), admin |
| Dec 13–15 | Connect the app to the backend, server online with HTTPS, end-to-end testing |
| Dec 16–17 | Release prep: store listings, privacy policy, test builds on both stores |
| Dec 18–22 | UI/UX redesign: logo, app icon, Amharic + English |
| Dec 23 | Submit to Apple and Google |

**How the app makes money**
- The customer pays a small **booking fee in the app** to reserve a slot. The fee goes to the company.
- The service itself is paid between customer and provider (cash, Telebirr, anything): not our business.
- Payment goes through **Chapa** (covers Telebirr, CBE Birr, M-Pesa and cards). Only the company needs merchant verification. Providers need nothing and are listed right away.
- Fee rules: refunded if the provider cancels; kept on a no-show. The fee can be set to 0 (free first booking, launch month) with a setting, no app update.
- Fee amount: to be decided (around 10–20 birr). Provider subscriptions: maybe later.

**Growth features for v1**
- Each provider gets a share link and a QR code to post on Telegram, TikTok and their shop door
- Promo switch: free first booking, or a free launch month
- Referral codes: invite a friend, both get a free booking (moves to January if time is short)
- Amharic + English

**Market plan**
- Start where competitors aren't: appointments (salons, barbers, spas, beauty, then more), one area of Addis first, providers signed up by hand before launch.
- Launch into Genna (Jan 7) and Timket (Jan 19), the busiest weeks for beauty and salons.
- TikTok, Telegram channels and small local influencers.
- Later: cinemas and hotels, to become one app for everything people book in Ethiopia.

**Still to decide:** the app's name (needed for the trade license), the booking-fee amount.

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
  - 108 tests, with login code at 97% coverage
- **2026-12-08: backend piece 3/5, categories and providers, done.**
  - 8 categories with Amharic names
  - provider onboarding in one step, live right away; a second onboarding is refused safely
  - services with exact birr prices, weekly hours with a lunch break, days off
  - customers search, filter by category and area, sort (newest, rating, price, popular) and open a provider's page
  - suspended businesses and disabled accounts disappear from customer views
  - every business gets a permanent share-link name for its future web page and QR code
  - `pnpm db:seed-demo` adds 6 demo providers for testers and app reviewers
  - 194 tests

- **2026-12-08: first run on a real phone** (Samsung Galaxy S20, Android 13) against the new server, after reinstalling the Android build tools lost in the format:
  - login with phone + code ✅, choosing Provider ✅, onboarding and publishing a business ✅, the business showing to customers straight away ✅
  - the provider dashboard waits for piece 4: it also loads bookings and notifications, which don't exist yet

- **2026-12-09: backend piece 4/5, time slots, bookings and notifications, done.**
  - free time slots every 30 minutes in Addis Ababa time, with an hour's notice, breaks, days off and paused businesses respected
  - booking with a reference like `BE-7KQ2MX`; confirmed at once with instant booking, otherwise waits for the provider
  - **booking for someone else:** the provider sees who is coming and who booked
  - the database itself refuses double bookings, even when two people tap the same time at once
  - customers cancel or move bookings; providers accept, decline, start, complete or mark a no-show, each only at the right time
  - in-app notifications for both sides, with an on/off switch
  - at most 3 upcoming bookings per customer at one business, so nobody can fill a barber's day
  - the provider dashboard's "not found" errors from the phone test are gone
  - demo customer `+251911000010` with 3 upcoming bookings
  - 258 tests

- **2026-12-09: safe retries for bookings (Stripe-style idempotency keys).** If a weak connection or a double tap sends "book" twice, the customer gets their one booking back, never a second booking or a false "slot taken". The app now sends a one-time key per booking attempt. Sources in `docs/ENGINEERING-PRINCIPLES.md`.

- **2026-12-09: backend piece 5/5, admin, done. The backend rebuild is complete.**
  - admins see and search every user, business and booking
  - suspend or restore an account; a suspended user is signed out everywhere at once
  - approve, suspend or reject a business; suspended ones vanish for customers, but booked customers keep their bookings
  - add, rename and hide categories
  - overview and reports with totals and recent activity
  - every admin action is recorded in a log the database won't let anyone edit or delete
  - all 10 admin routes are refused to everyone except admins, checked by a test
  - 306 tests

- **2026-12-09: app: returning users and expired logins.**
  - Signing in again goes straight to your home screen; only new users see account setup.
  - A provider who never finished their business is taken back to business setup.
  - An expired login renews itself quietly; requests that expire together share one renewal.
  - A suspended account or a refused login returns to the welcome screen with the reason.
  - A dropped connection never signs anyone out.

- **2026-12-09: first two-phone test (provider on a Galaxy S20, customer on a Galaxy M13), and its fixes.**
  - The customer home now shows businesses from the whole city, not just Bole.
  - A business page loads its real open times; one with none says so instead of crashing.
  - The profile tab shows the signed-in person; "Edit Profile" changes your name.
  - A customer can list a business with the same account, and a provider can switch to booking, as on Airbnb.
  - "Log out" really signs out; providers got a "Sign out" button.

- **2026-12-09: reviews and photos.**
  - **Reviews:** customers rate a completed visit (stars and an optional comment) within 30 days, one per booking, as Fresha does. Business pages show real reviews. Businesses reply once, in public. Ratings update in the same transaction (decision 14).
  - **Photos:** profile photo, business cover and a gallery of up to 8. The server re-encodes every photo, so fake files are refused and the GPS position and phone details are removed. Photos are shrunk for mobile data (decision 15).
  - **Security fix:** photos can only be set through the upload routes. Before, someone could claim another person's photo and get it deleted.
  - The business sign-up's fake "upload logo/cover" tiles are now a real cover photo.
  - Backend: 342 tests. App: 82 tests.
- **2026-12-09: full check and account deletion.** Every screen was checked for demo text, made-up data and errors. Fixed:
  - **Delete account**, which Apple and Google Play require: on the You tab and the Business tab, with a web page at `/legal/delete-account` for the Play Console. It erases the person, ends every session and cancels upcoming bookings (decision 13).
  - The business **Calendar tab** showed invented appointments. It now shows the real bookings for each day.
  - The **Booking history badge** was always "2". It now counts real upcoming bookings.
  - The **code screen** always showed "Demo code: 123456". It now shows a test-mode note only when no SMS was sent.
  - **Sign-up** sent `mock://photo.jpg` to the server as the person's photo. The photo option is gone until uploads exist.
  - The walk-in booking button, which only showed "next phase", is removed.
  - Backend: 317 tests. App: 54 tests.
- **2026-12-09: real booking references in the app.** The confirmation screen, the customer's bookings, the provider's appointment details and the admin's booking details all show the server's reference (like `BE-7KQ2MX`), the same one on every side, so a customer can read it out and the provider finds the booking.

- **2026-12-09: admin screens on real data.** Every admin screen already called the new backend; the fields were checked one by one against it. Also:
  - activity reads as sentences ("Hanna suspended an account · 5 min ago") instead of codes
  - opening hours show day names
  - adding a category offers the same icons customers see, instead of an emoji box
  - admins can sign out

- **2026-12-09: the "coming soon" buttons, finished.**
  - **Privacy Policy and Terms of Service:** written (BookEthio, Addis Ababa, 13+) and served by the backend at `/legal/privacy` and `/legal/terms`. The same pages open in the app and will go in both store listings, which Apple and Google require.
  - **Help & Support and Business support:** answers to common questions. The support email will appear once the organisation email exists (one setting: `app/lib/config/support_config.dart`).
  - **Business page:** tap the phone number to call, or the address to open Google Maps.
  - **Preferred area:** remembered, and Home starts there.
  - **Provider Business tab:**
    - Insights show this month's bookings, earnings, completed and cancelled.
    - Verification explains Pending and Verified.
    - Location opens the business details.
    - Payouts is hidden until payments exist.
  - Left for later: reviews (step 4) and photo uploads (step 4).
  - **Found:** Ethiopia's data protection law may require hosting in Ethiopia. Check before choosing a host (see `docs/ENGINEERING-PRINCIPLES.md`, decision 12).

- **2026-12-09: real booking references in the app.** The confirmation screen, the customer's bookings, the provider's appointment details and the admin's booking details all show the server's reference (like `BE-7KQ2MX`), so customer, provider and support quote the same code.

- **2026-12-09: BOTA product spec reviewed** against the code ([review](docs/BOTA-REVIEW.md)). Decided 2026-12-10: name BOTA for now, BOTA-only booking fee at launch, chair count in Phase 1.
- **2026-12-09: Phase 0 done** (PR #15): unanswered requests expire after 24 hours, "declined" is its own status, a background job timer, a fair rating order, opening hours set in one place.
- **2026-12-10: chair count** (PR #16): a business can serve several customers at the same time; the database still prevents double booking, per chair.
- **2026-12-10: dev tools.** VS Code extensions installed; developer setup written above.

- **2026-12-10: full end-to-end check, run in a real browser** (customer and provider side by side): login, browse, book, accept, cancel, notifications. Fixed what it found:
  - The provider dashboard was a stub that always said 0. It now shows today's numbers, requests waiting for an answer, and today's schedule.
  - Provider booking tabs: in-progress and no-show bookings were under Pending; cards had no date; the badge showed the tab, not the real status; only allowed actions are offered now, and risky ones ask first.
  - Home greeted everyone as "Hanna" and the booking summary said "Customer": placeholders. Businesses with no reviews read "New" instead of 0.0.
  - The server refused PATCH and DELETE from browsers (CORS).
- **2026-12-10: Phase 1:**
  - **Reminders** 24 h and 2 h before, in the app and by SMS to the person coming; each at most once, even after a restart (decision 21).
  - **Cancellation policy** on every business page: the free-cancellation rule plus the business's own words.
  - **Browse without an account:** the app opens on Home; sign-in (phone, one code, name) only when booking, and it comes back to the same place. Welcome and account-type screens removed (decision 23).
  - **Push notifications, server side:** phones register, every notification is pushed once through Firebase (outbox, decision 22). Off until the Firebase key is set.
  - Backend: 415 tests. App: 124 tests.
- **2026-12-11: Push notifications in the app (Android):** the phone registers by Firebase Installation ID (FCM's replacement for the deprecated registration token) after sign-in and is removed before sign-out. A push while the app is open shows a short message and refreshes bookings; tapping one opens Notifications. App: 132 tests.

- **2026-12-11: Push tested on a real phone:** a booking accepted on the web reached the phone in about 5 seconds.
- **2026-12-11: Phase 2, piece 1 of 5: deposits (backend)** (decisions 24-26):
  - Each business sets a deposit: a percent, a fixed amount or the full price (at least 10% and ETB 50), plus a free-cancel window (default 24 h).
  - Booking holds the slot for 15 minutes while the customer pays. Paid = confirmed at once, from the return page, a check job or a webhook, only once.
  - Cancel before the window: deposit back minus the gateway fee, or one free move. Later, or no-show: the business keeps it. Business cancels: full refund.
  - Refunds go out through a queue that retries. Late or double payments are refunded.
  - Built against a test gateway; Chapa (API v2) and telebirr plug in next. Backend: 460 tests.

- **2026-12-11: Phase 2, piece 2 of 5: Chapa (API v2)** (decision 27):
  - A business adds its bank or telebirr wallet once. Each deposit then splits at Chapa: 90% straight to the business, 10% to BOTA.
  - Chapa's webhooks are signature-checked, then every payment is confirmed with Chapa's own API; repeats change nothing.
  - Refunds that Chapa is still processing are followed until done.
  - Tested against a stand-in for Chapa's API. Backend: 502 tests.

- **2026-12-11: First real Chapa test (test mode):** a customer on the web booked, paid the ETB 50 deposit on Chapa's page, and the booking confirmed; the business (on a phone) got the push. The business then cancelled and Chapa refunded at once. What it taught us, now fixed:
  - Chapa adds its fee on top for the customer (ETB 50 deposit → ETB 51.25 paid). The server accepts that and the business still gets its full share.
  - When the customer isn't at fault (business cancels, double or late payment), the refund now includes that fee too; BOTA bears it.
  - Backend: 506 tests.

- **2026-12-11: Phase 2, piece 3 of 5: payments in the app:**
  - Customers see each service's deposit on the business page. "Book and pay ETB 50" holds the time and opens the pay screen: a 15-minute countdown, the way to pay, and the cancellation rule in plain words. After paying on Chapa's page, the booking confirms on its own when they come back.
  - Booking cards show "Pay to confirm" with a Pay button, the deposit paid, and refund progress. The cancel dialog says whether the deposit comes back.
  - Businesses get "Deposits and payouts": percent, amount or full price with a live example, the free-cancel window, and the bank or wallet they're paid into (only the last 4 digits are shown back). Appointment cards show the deposit paid; cancel and no-show say what happens to it. No-show unlocks 15 minutes after the start, like the server.
  - App: 157 tests.

- **2026-12-11: Every payment rule tried live** (Chapa test mode, from the app and against the real server): book and pay from the app, the business's new deposit setting reaching customers at once, unpaid holds released after 15 minutes, move once (a second move refused), early cancel refunded (ETB 100), business cancel refunded with the fee (ETB 51.25), cancel before paying (nothing to refund), late move refused and late cancel keeping the deposit, no-show refused before 15 minutes after the start. All matched the rules.
- **telebirr direct is parked:** customers with telebirr will later pay straight from telebirr without Chapa's page; everyone else (CBE, banks, cards) uses Chapa. It needs Ethio Telecom merchant credentials, so it comes after launch-critical work.

- **2026-12-11: Phase 2, piece 4: admin for payments** (decision 28):
  - A paid no-show is now recorded with its time, and the customer is told at once. They can dispute it once, within 24 hours, with a reason ("I was there: dispute" on the booking card); the business is told.
  - Admins get a **Payments** screen: *Needs attention* (open disputes: refund the customer or keep the no-show, with a note both sides see; refunds that failed: try again, or mark settled by hand with the transfer reference), *Owed* (deposits BOTA holds for businesses without a payout account: earned, sent, on hold, and the account to send to; recording a payout tells the business and can't exceed what is owed), and *All payments* with fees, split and refund.
  - Every admin action goes in the audit log. Also fixed: admin screens crashed in debug builds when reloading or searching.
  - Backend: 519 tests. App: 164 tests.

- **2026-12-11: No-show disputes tried live** (Chapa test mode): refund path refunded ETB 102.50 (deposit + fee) at Chapa; reject path kept the deposit; notifications, the one-dispute limit and the audit log all worked.

- **2026-12-11: Phase 3, piece 1: share links and QR codes** (decision 29):
  - Every business has a booking link, `<address>/b/<name>`, under "Your booking link and QR code" in its business tab: a QR code to show or print, copy, and share to Telegram or WhatsApp.
  - Opened in a browser, the link is a web page with the services, prices and deposits, and a preview card when pasted into chats. "Book in the BOTA app" opens the app straight on that business.
  - The https link will open the app directly once BOTA has its own domain and release signing key (`ANDROID_CERT_SHA256`).
  - Backend: 526 tests. App: 167 tests.

- **2026-12-11: Phase 3, piece 2: real SMS, ready to switch on** (decision 30):
  - Login codes can go through **AfroMessage** or **GeezSMS**; one setting picks the company (`SMS_PROVIDER` plus its token in `backend/.env`).
  - If the company fails, the person is told and can ask for a code again at once.
  - **Tried live 2026-12-11 with AfroMessage:** the login code arrived on a real phone. A beta (testing) account only sends to numbers verified in its dashboard; refusals are now logged with AfroMessage's reason.
  - Before launch: AfroMessage approval out of beta (needs the business license) and the sender name "BOTA".
  - Backend: 540 tests.
- Amharic everywhere is postponed: the app stays English, with the language switch for Amharic later.

**Next session:** Phase 4, starting with hosting (where to host, then the server, domain and HTTPS).

**Chapa test setup** (keys in `backend/.env` only, never commit or paste them): `CHAPA_SECRET_KEY`, `CHAPA_WEBHOOK_SECRET`, and `PUBLIC_BASE_URL` = an https address for this server. For testing that's a Cloudflare tunnel (`cloudflared tunnel --url http://localhost:3000`), whose address changes on every start: then update `PUBLIC_BASE_URL` and the webhook URL in Chapa (`<address>/payments/webhooks/chapa`, type Chapa Signature).

**Open question:** whose Chapa balance a refund of a split payment comes from (business subaccount or BOTA). Check in the Chapa dashboard before live money.

**Push key:** saved as `backend/firebase-key.json` (git-ignored) and in `backend/.env` as `FCM_SERVICE_ACCOUNT`; rotate it before launch, since it was shared in chat. `app/android/app/google-services.json` is also kept out of git: download it again from the same project on a new machine.

## What the app already has (screens built, needs the backend)

- **Customer:** browse categories, search providers, provider profiles, book a time, my bookings (cancel or reschedule), notifications, English and Amharic
- **Provider:** onboarding, business profile, services, weekly hours and days off, accept or decline bookings, instant booking
- **Admin:** overview, reports, users, businesses, verification, categories, bookings

## What's left

See [docs/ROADMAP.md](docs/ROADMAP.md) for the full list. Biggest items:
- Booking-fee payments (Chapa)
- Share links, QR codes, promos and referrals
- Real SMS
- Amharic on every screen
- The name, logo, app icon and UI/UX redesign
- Store release
