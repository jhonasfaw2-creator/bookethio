# Roadmap

The work left before and after launch, as of 2026-12-11. What is already built is in [CHANGELOG.md](CHANGELOG.md). Overall progress is in the [README](../README.md#status).

Deadline: submit to the App Store and Google Play by **2026-12-23**.

## Phase 4: launch

### Hosting (next)
- [ ] Choose where to host. Ethiopia's Personal Data Protection Proclamation 1321/2024 may require personal data to stay in Ethiopia (decision 12). Compare Ethiopian hosts with hosts abroad on law, price and reliability.
- [ ] Server with Docker, PostgreSQL, HTTPS and a domain.
- [ ] Nightly off-site database backups, with one restore tested.
- [ ] Photos on durable storage (`PhotoStore` in `backend/src/lib/photos/store.ts` is the swap point).
- [ ] Production `.env`: live Chapa key (`CHAPA_LIVE_…`), `SMS_PROVIDER=afromessage` with the sender name, a new `JWT_SECRET`, and `PUBLIC_BASE_URL` set to the domain.
- [ ] Chapa webhook URL pointed at `<domain>/payments/webhooks/chapa`.
- [ ] Daily `pnpm db:prune-idempotency`.
- [ ] Error tracking: set `SENTRY_DSN` (the setting exists; the Sentry client is not wired in yet).
- [ ] `ANDROID_CERT_SHA256` set from the release key, so `https://<domain>/b/<slug>` opens the app.

### Before real users (outside the code)
- [ ] AfroMessage account out of beta (needs the business license) and the "BOTA" sender name approved.
- [ ] Rotate the Firebase service-account key; the current one was shared in chat.
- [ ] Find out in the Chapa dashboard whose balance a refund of a split payment comes from (the business subaccount or BOTA).
- [ ] Support email, then set it in `app/lib/config/support_config.dart`.

### UI/UX from scratch
- [ ] Final name, logo and app icon. Then:
  - set the app ID (now `com.example.ethio_booking`);
  - set the Android label (now `ethio_booking`);
  - replace the leftover "BookEthio" text in the app and in `backend/legal/`.
- [ ] New design system: spacing, type, colour and layouts, designed around how people decide and build habits.
- [ ] Consistent empty, loading and error states on provider and admin screens.
- [ ] Accessibility labels; testing on small phones.
- [ ] Move from `package:flutter/material.dart` to `material_ui` (about 100 deprecation notes).

### Store submission
- [ ] Release signing key (Android), store listings, screenshots, privacy policy URL.
- [ ] Google Play closed test: 12 testers for 14 days ([BUSINESS-PLAN.md](BUSINESS-PLAN.md#2-the-google-play-testers-12-people-14-days)).
- [ ] iOS build on a borrowed or rented Mac (or Codemagic), and Apple submission.

## Postponed

- **Amharic on every screen.** The app launches in English, and the language switch stays for later.
- **telebirr direct.** Customers with telebirr would pay without Chapa's page. Needs Ethio Telecom merchant credentials. Everyone pays through Chapa until then.

## Phase 5: after launch

Driven by what real users do:

- Referral codes and loyalty.
- Group booking.
- Maps and "near me" (businesses have no coordinates yet).
- A Telegram bot for providers.
- A virtual queue: join the line from home.
- More areas of Addis, then more categories, then cinemas and hotels.
