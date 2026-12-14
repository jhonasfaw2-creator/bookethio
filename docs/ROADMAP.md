# Roadmap

The work left before and after launch, as of 2026-12-13. What is already built is in [CHANGELOG.md](CHANGELOG.md). Overall progress is in the [README](../README.md#status).

Deadline: submit to the App Store and Google Play by **2026-12-23**.

## Phase 4: launch

### Hosting (next)
- [ ] Choose where to host. Ethiopia's Personal Data Protection Proclamation 1321/2024 may require personal data to stay in Ethiopia (decision 12). Compare Ethiopian hosts with hosts abroad on law, price and reliability.
- [ ] Server with Docker, PostgreSQL, HTTPS and a domain.
- [ ] Nightly off-site database backups, with one restore tested.
- [ ] Photos on durable storage (`PhotoStore` in `backend/src/lib/photos/store.ts` is the swap point).
- [ ] Production `.env`: `TRUST_PROXY=1` (behind the HTTPS proxy), `STORE_REVIEW_PHONE` and `STORE_REVIEW_CODE` for the store reviewers, live Chapa key (`CHAPA_LIVE_…`), `SMS_PROVIDER=afromessage` with the sender name, a new `JWT_SECRET`, and `PUBLIC_BASE_URL` set to the domain.
- [ ] Chapa webhook URL pointed at `<domain>/payments/webhooks/chapa`.
- [ ] Daily `pnpm db:prune-idempotency`.
- [ ] Error tracking: set `SENTRY_DSN` (the setting exists; the Sentry client is not wired in yet).
- [ ] `ANDROID_CERT_SHA256` set from the release key, so `https://<domain>/b/<slug>` opens the app.

### Before real users (outside the code)
- [ ] AfroMessage account out of beta (needs the business license) and the "BOTA" sender name approved.
- [ ] Rotate the Firebase service-account key; the current one was shared in chat.
- [ ] Find out in the Chapa dashboard whose balance a refund of a split payment comes from (the business subaccount or BOTA).
- [ ] Support email, then set it in `app/lib/config/support_config.dart`.

### App work still open
- [x] **Locations** (2026-12-13): phone-GPS pin for businesses, Near me with distance for customers. Left: a map to drag the pin (needs a Google Maps key, or a paid tile host).
- [ ] ~~Precise locations~~ (owner to decide: before or after launch, about a day). A "Pin your place" step at sign-up (current location plus a draggable map pin; the typed area stays as the label), location permission for customers, "near me" sorting and "1.2 km away" on cards. Needs coordinates on the server and a map provider (Google Maps key, or OpenStreetMap).
- [x] **Add to calendar** on a booking, and Call the business.
- [x] **Notifications list** redrawn.
- [x] **Deposit and payout page** made minimal.
- [ ] **Admin screens** (only the BOTA team sees them): BOTA headers done; bodies still the old look; optional before launch.
- [ ] **Push on the A06:** the phone couldn't reach Firebase Installations; check its Private DNS, VPN or data saver, then confirm a push arrives.
- [ ] Motion still to build: tab bar shrinking on scroll, card growing into the business page.
- [ ] Any other overflow the owner finds on the A06 (the app logs each one with its location).
- [ ] Owner's full run on the phone, start to finish, as a new customer and a new business.

### Name, ID and look
- [ ] Final name, logo and app icon. Then:
  - set the app ID (now `com.example.ethio_booking`; Google Play refuses `com.example` IDs);
  - set the Android label (now `ethio_booking`);
  - replace the leftover "BookEthio" text in the app and in `backend/legal/`.
- [x] New design system and redesigned screens: Home, booking, Bookings, business side, first launch, sign-in, You and settings, service sheet, payout picker.
- [ ] Accessibility labels; testing on small phones.
- [ ] Move from `package:flutter/material.dart` to `material_ui` (deprecation notes only; not blocking).

### Store submission
- [x] Store listing text, content rating, data safety, privacy labels, reviewer notes (`docs/store/LISTING.md`).
- [ ] Screenshots: the tools are ready (`docs/store/capture.sh`, `make_store_screens.py`); take them on the phone with demo businesses.
- [x] App icon in every size, Play icon, App Store icon and Play feature graphic (`docs/store/art/`).
- [ ] Privacy policy and terms pages live at a public URL (needs hosting); data-safety form (Play) and privacy labels (Apple).
- [ ] Google Play account: personal (12 testers for 14 days before publishing) or organisation (needs business papers) ([BUSINESS-PLAN.md](BUSINESS-PLAN.md#2-the-google-play-testers-12-people-14-days)).
- [ ] Release signing key (Android).
- [ ] iOS build on a borrowed or rented Mac (or Codemagic), and Apple submission.

## Owner's new areas (asked 2026-12-14)

- [x] Walk-ins (appointments and walk-ins).
- [x] Customer list with visit history and notes (customer relationships).
- [ ] Staff: profiles, each person's services and hours, choosing a stylist, staff sign-in.
- [x] Live line: join from the app, place and wait, call, seat, skip.
- [ ] Reports and money: full revenue including pay-at-shop, by service, staff and day, busy hours, expenses, export.
- [x] Growth: loyalty card, offers, come-back reminders.
- [ ] Referrals (needs the owner to choose the reward and how to stop abuse).
- [x] Group bookings (weddings and friends): side-by-side seats, one booking.
- [x] Home visits: per service, with a fee; "Comes to you" in search.
- [x] Gifts paid through Chapa, redeemed with a code at the business.
- [x] Quick booking on the web from the QR code (service, time, SMS code, Chapa); everything else in the app.

## Postponed

- **Amharic on every screen.** The app launches in English, and the language switch stays for later.
- **telebirr direct.** Customers with telebirr would pay without Chapa's page. Needs Ethio Telecom merchant credentials. Everyone pays through Chapa until then.

## Phase 5: after launch

Order: fix what real users report first, then version 2. Nothing here is started.

### v1.1: from the first users' comments (first 2 to 4 weeks)
- [ ] Times always in Addis Ababa time, whatever the phone's time zone (people booking from abroad). Postponed by the owner on 2026-12-14.
- [ ] Send the sign-in code once per tap (seen: one tap made about four requests when AfroMessage refused).
- [ ] Google and Apple sign-in together (App Store rule 4.8), still asking for a phone number once.
- [ ] Fix whatever the first businesses and customers report (crashes, overflow, confusing words).
- [ ] Watch weekly: active businesses, bookings, repeat customers, no-shows, deposits paid vs skipped.
- [ ] Amharic on every screen (the switch is already there).
- [ ] Ethiopian time and calendar: "3 ሰዓት" for 9:00 AM, Ethiopian dates, holiday reminders (Meskel, Timket, Fasika). About a day.
- [ ] Motion left from the redesign: tab bar shrinking on scroll, card growing into the business page.
- [ ] Accessibility labels; small phones.
- [ ] Map to drag the business pin (needs a Google Maps key or a tile host).
- [ ] Rotate the Firebase key; move to `material_ui` (deprecation notes only).

### Version 2: features (about 1 to 3 months after launch)
1. [ ] **Staff:** each person's profile, services and hours; customers choose a stylist; staff sign in and see only their own day.
2. [ ] **Reports and money:** all revenue including pay-at-shop, by service, staff and day; busy hours; expenses; export to Excel.
3. [ ] **Book through Telegram:** a BOTA mini app and bot; booking from a link without installing; new bookings and reminders sent in Telegram (free, cuts SMS cost).
4. [ ] **Referrals:** invite a friend, both get a reward (owner picks the reward and the abuse limits).
5. [ ] **Reliable customer badge:** customers who always show up can skip the deposit where the business allows it.
6. [ ] **telebirr direct** (needs Ethio Telecom merchant credentials).
7. [ ] **Wedding packages:** a team going to the venue, several services in one group booking.
8. [ ] **BOTA Pro** (optional paid plan, see [BUSINESS-PLAN.md](BUSINESS-PLAN.md#6-how-bota-makes-money)).

### Later
- Search by voice in Amharic and Afaan Oromo.
- Mini apps inside telebirr / M-PESA.
- More areas of Addis, then other cities; then cinemas and hotels.
