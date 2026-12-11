# BOTA spec review: audit, disagreements and revised plan

> **Update 2026-12-11:** the payment model changed. Instead of a BOTA-only booking fee, each business sets a deposit and BOTA keeps 10% of it, split at Chapa so BOTA never holds the business's share (decisions 24–27 in [ENGINEERING-PRINCIPLES.md](ENGINEERING-PRINCIPLES.md)). The risks named below (settlement, refunds of provider money) are handled there: Chapa subaccount splits, a refund outbox, and a live test in Chapa test mode.

Date: 2026-12-09 · Reviewed against `main` at 7242d4a (backend 342 tests, app 82 tests, CI green).
Status: approved 2026-12-10. Phases 0–3 are built; current status is in the [README](../README.md) and [ROADMAP.md](ROADMAP.md). This file is kept as the record of the review and is not updated.

Every "existing state" below was checked in the code, not taken from the README.

---

## 1. Summary

The codebase is a **good foundation** for the booking core: the data rules live in the database, money is in santim, prices and durations are copied into each booking, booking creation is idempotent, admin actions are audited and append-only, and photo uploads are re-encoded. Keep it. No rewrite, no microservices.

The spec is a good long-term vision, but **five of its assumptions are wrong or risky for a first Ethiopian release**:

1. **The biggest gap isn't in the spec's Priority 1 at all: a business can only serve one customer at a time.** The overlap rule (`drizzle/0005_bookings_no_overlap.sql`) is per business. A barbershop with three chairs can take one booking per time slot. The spec defers "staff and resource management" to Priority 3; for barbers and salons, a simple *number of chairs* is a launch requirement.
2. **Deposits paid to providers with a commission (spec §5) is the riskiest choice in the document.** It makes BOTA collect money on behalf of other businesses. That needs provider KYC, settlement, refunds of provider money, chargeback liability, and a legal answer on payment aggregation in Ethiopia. A **BOTA-only booking fee** (already the plan in the README) avoids all of that at launch.
3. **The target market is too broad.** Home cleaning, tutoring and consultations have different shapes (provider travels to the customer, sessions sold in packages). Launch with one category family.
4. **Group booking, feedback voting, referrals, loyalty and promotions should all wait until after launch.** None of them is needed to prove the core promise.
5. **The 2026-12-23 store deadline cannot carry the spec's Priority 1.** It can carry a smaller Priority 1 (section 8 below).

---

## 2. Repository audit (section A)

### Implemented and tested
| Area | Evidence |
|---|---|
| Phone OTP login, refresh-token rotation, logout, token version revoke | `src/modules/auth/*`, 5 test files |
| Roles CUSTOMER / PROVIDER / ADMIN, ownership checks | `userRole` enum; `/providers/me/*` routes scoped to the owner; `admin-guard.test.ts` |
| Business, services (soft delete), weekly hours with one break per day, days off | `businesses`, `services`, `workingHours`, `daysOff` tables |
| Slot calculation on the server | `slots.ts`, `availability.service.ts`; fixed 60 min notice, 60 days ahead |
| Instant vs approval mode | `businesses.instantBooking`; new booking is CONFIRMED or PENDING |
| No double booking, decided by the database | exclusion constraint `bookings_no_overlap` |
| Idempotent booking creation | `idempotency_keys` table, `idempotent-booking.test.ts` |
| Price and duration snapshot | `bookings.priceSantim`, `bookings.durationMins` |
| Booking for someone else | `guestName`, `guestPhone` |
| Customer cancel and reschedule (before start) | `PATCH /me/bookings/:id` |
| Provider accept, decline, in-progress, complete, no-show, cancel | `TRANSITIONS` in `provider-booking.service.ts` |
| In-app notifications and preferences | `notifications`, `notificationPrefs` |
| Verified reviews (completed booking, 30 days, one each), one reply | `reviews` module |
| Photo uploads, EXIF/GPS removed, path-traversal guard | `photos` module, `lib/photos/*` |
| Admin: users, businesses (status), categories, bookings, overview, audit log | `admin` module, append-only `admin_audit_log` |
| Account deletion (Apple 5.1.1(v), Google web link) | `DELETE /auth/account`, `/legal/delete-account` |
| Rate limiting | `@fastify/rate-limit`, 100/min default |
| Search by name or service, filter by category and area, sort | `public.service.ts` |

### Partial
| Area | What's there | What's missing |
|---|---|---|
| Amharic | `Locale('am')` registered | **Placeholder only.** Every screen's text is hard-coded English. No translation files. |
| Booking statuses | 6 states | No `DECLINED` (decline is stored as CANCELLED by provider), no `EXPIRED`, no `AWAITING_PAYMENT` |
| Provider verification | PENDING / APPROVED / REJECTED / SUSPENDED, set by admin | No way for a provider to *submit* anything for review |
| Ranking | sort by rating | Raw average first, count second: one 5★ review beats 200 reviews at 4.8★ |
| Share links | `businesses.slug` exists, fixed at creation | No web page, no deep link into the app, no QR |
| Provider insights | dashboard with counts | No money figures (there's no money yet) |
| Booking rules | notice 60 min, 60 days ahead | Fixed in code; no per-business setting, no buffer time |
| SMS | mock sender; production refuses to start with mock | No real provider |
| Deployment | Dockerfile, health and readiness checks, uploads volume | No host, no HTTPS, no backups, no monitoring |

### Missing
- **Capacity**: more than one customer at the same time (chairs, staff).
- **Browsing without an account**: `destinationFor(null)` sends everyone to the welcome screen.
- **Background jobs**: nothing runs on a timer. So: no reminders, and **a PENDING booking holds its slot forever** if the provider never answers.
- **Payments** of any kind.
- **Push notifications.**
- Group booking, promotions, loyalty, referrals, feedback board, review editing or reporting.

### Broken or risky now
- **PENDING never expires** (see above). A provider who ignores requests silently blocks their own calendar.
- **Provider can cancel a CONFIRMED booking at any time before it starts**, with no reason and no limit. Fine without money; not fine once a customer has paid.
- **Duplicate hours**: `businesses.openTime/closeTime` and the `working_hours` table both describe opening hours. Small, but a source of drift.
- **Name**: the spec says BOTA; the code, bundle IDs and legal pages say BookEthio. The **app ID can't change after the first store submission**, so decide the name before submitting.

---

## 3. Feature-by-feature assessment (sections B and E)

Recommendation key: **Keep** · **Simplify** · **Later** · **Remove** · **Replace** · **Decide** (needs research or a business decision).

| Feature | Existing state | Recommendation | Priority | Dependencies | Main risks |
|---|---|---|---|---|---|
| Browse without account | Missing | **Keep** | P1 | Public routes already exist; app routing change | Low |
| OTP at checkout, lightweight account | OTP done; sign-up asks name + type first | **Simplify**: ask only for name at checkout | P1 | Browse without account | Low |
| Search, categories, area filter | Done | **Keep** | P1 | – | – |
| Distance search | Missing; location is free text | **Later** | P3 | Geocoding, map data quality in Addis | Bad addresses |
| Ranking | Raw average | **Replace** with a confidence-adjusted (Bayesian) average | P1 | – | Very low; a few lines |
| Business profile | Done (photos, hours, reviews, services) | **Keep**; add cancellation policy text | P1 | – | – |
| Service images, per-service deposit, buffer | Missing | **Later** | P3 | Payments | Scope creep |
| **Capacity (chairs/staff count)** | **Missing** | **Keep, and move up to P1** | **P1** | Schema change, overlap rule | Concurrency: must stay enforced by the database |
| Instant / approval modes | Done | **Keep** | P1 | – | – |
| Approval expiry | Missing | **Keep** | P0 | Background job | Calendar blocked forever |
| Reschedule and cancel rules | Done, fixed rules | **Keep**; add per-business cut-off later | P1 | – | – |
| Booking for another person | Done | **Keep** | – | – | – |
| Provider calendar, hours, breaks, days off | Done | **Keep** | – | – | – |
| Payments: BOTA booking fee | Missing | **Keep** (launch model) | P1 | Chapa merchant account, legal check | Gateway outages |
| Payments: provider deposits + commission | Missing | **Decide**, then **Later** | P2+ | Chapa subaccounts, provider KYC, legal opinion | Regulatory, chargebacks, refunds |
| Full upfront payment | Missing | **Later** | P3 | Same as deposits | Same, larger amounts |
| Multiple gateways | – | **Remove** for now; one gateway behind an interface | – | – | – |
| Group booking | Missing | **Later** (after launch); sequential when built | P3 | Capacity, payments | Partial failures in one checkout |
| Reviews + reply | Done | **Keep** | – | – | – |
| Review edit / report / photos | Missing | **Later**; report first | P2 | Admin moderation queue | Abuse |
| In-app notifications | Done | **Keep** | – | – | – |
| Reminders (24 h, 2 h) | Missing | **Keep** | P1 | Background job, SMS or push | Duplicate sends |
| Push notifications | Missing | **Keep** | P1 | Firebase project, APNs on the Mac | Setup time |
| Real SMS | Mock | **Keep** (OTP needs it) | P1 | Local SMS provider contract | Delivery rate, cost |
| Share link + web page | Slug only | **Keep** | P1 | Hosting, domain | – |
| QR code | Missing | **Keep** (it's a QR of the share link) | P2 | Share link | – |
| Source attribution | Missing | **Simplify**: one `source` field on bookings | P2 | Share link | – |
| Promotions (provider-funded) | Missing | **Later** | P3 | Payments with provider money | Refund rules |
| Platform promo (fee = 0) | Missing | **Keep**: one admin setting | P1 | Booking fee | – |
| Loyalty | Missing | **Later** | P4 | Real usage data | – |
| Referrals | Missing | **Later** | P3 | Payments, fraud checks | Fake accounts via cheap SIMs |
| Feedback board with voting | Missing | **Replace** with a "Send feedback" form + admin list | P2 | – | Moderation time |
| Admin + audit | Done | **Keep**; add booking/payment investigation once payments exist | P1 | – | – |
| Provider verification submission | Admin-only status | **Simplify**: keep open listing, verification badge set by admin after a phone call | P2 | – | – |
| Amharic | Placeholder | **Keep**, P1 for the core journey | P1 | **A human translator** | Bad machine translation hurts trust |
| Accessibility, mobile-first, slow networks | Partly | **Keep** in the UI/UX phase | P1 | – | – |

---

## 4. Challenging the assumptions (section C)

**Is the target market too broad?** Yes. The spec's list mixes two models: *customer comes to the business* (barber, salon, spa, nails, car wash) and *business goes to the customer* (cleaning, home maintenance, some photography). The second needs the customer's address, travel time between jobs and a service area: none of which exists. Tutoring and consultations are often sold as packages, not single visits.

**Which categories first?** Barbers, hair salons, beauty and nails, spa and massage, in one part of Addis. That's already the README's market plan, and it matches Genna (Jan 7) and Timket (Jan 19) demand. Car washes are a good second wave: same model, and they often have several bays (which is why capacity matters).

**Essential for customer adoption:** see prices and real free times without calling; book without creating an account first; a confirmation they trust (reference code, SMS); a reminder; Amharic.

**Essential for provider adoption:** **more than one chair**; nothing to pay to join; fewer no-shows (reminders first, deposits later); a link to post on Telegram and TikTok; simple enough to use on a cheap Android.

**Is the commission model sensible?** Technically yes: Chapa does support subaccounts and splits ([Chapa split payments](https://developer.chapa.co/integrations/split-payment)). Commercially it is weak at launch. On a 100 ETB deposit, a 10% commission is 10 ETB *before* the gateway fee, and BOTA carries the risk: Chapa's docs say the merchant is responsible for knowing its vendors, and disputes and chargebacks are charged to the merchant's account. A flat booking fee of similar size earns the same with none of the settlement work.

**One payment provider or several?** One (Chapa, which already covers telebirr, CBE Birr, M-Pesa and cards in its checkout), behind a small `PaymentGateway` interface so a second can be added later. Building two integrations before launch doubles the testing for no new users.

**What if payment succeeds but confirmation fails?** Design so this can't leave a mess:
1. The booking is created first, in `AWAITING_PAYMENT`, and **holds the slot** (it counts in the overlap rule) for a short time, e.g. 15 minutes.
2. The webhook is checked (signature) and then **re-checked with Chapa's verify call**, as Chapa's own docs advise, before anything changes ([Chapa webhooks](https://developer.chapa.co/integrations/webhooks)).
3. Payment and booking update in one database transaction, keyed by the transaction reference, so a repeated webhook does nothing.
4. If the payment arrives after the hold expired and the slot is gone, the system **refunds automatically** ([Chapa refund API](https://developer.chapa.co/refund)) and tells the customer.
5. A nightly job compares Chapa's records with ours (reconciliation).

**Safest deposit and refund architecture?** For launch: BOTA-only fee, no provider money. Fee refunded when the provider cancels or declines; kept on a late cancel or no-show; refunds go through the gateway's refund API only. Note: Chapa's fees are not refunded, so every refund costs BOTA the fee.

**Is Group Booking worth it in release 1?** No. It depends on capacity and payments, and a family can make three bookings today. Build it after launch, sequential first, exactly as the spec says.

**Is the ranking fair and hard to game?** The proposal is right in direction. Start with a Bayesian average (rating pulled toward the category average until there are enough reviews). Add completion rate and cancellations later, once there's data. Since only completed bookings can review, fake reviews need fake bookings that the provider marks completed: watch for providers completing many bookings from new accounts.

**Simplest useful referral and loyalty?** Referral: none at launch. Later, "your friend's first booking fee is free, and so is your next one", paid only after the friend's booking is completed. Loyalty: none at launch; providers can already offer their regulars something in person.

**Features that add operational work:** feedback voting (moderation), referrals (fraud), provider deposits (settlement, disputes), provider promotions (refund rules), group booking (partial cancellations).

**With limited resources, I would remove:** group booking, loyalty, referrals, provider promotions, the voting board, distance search, multiple gateways, full upfront payment.

---

## 5. Ethiopian context (section D)

**Verified:**
- Chapa offers transaction initialize/verify, webhooks with an HMAC signature, refunds, and split payments with subaccounts settling in ETB ([split](https://developer.chapa.co/integrations/split-payment), [webhooks](https://developer.chapa.co/integrations/webhooks), [refund](https://developer.chapa.co/refund)).
- Chapa's docs describe the signature headers inconsistently across pages, so the exact check must be confirmed in the dashboard or with Chapa support.
- Chapa says the merchant is responsible for its vendors (KYC) and is charged for disputes and chargebacks.

**Assumptions that need confirmation (with Chapa and an Ethiopian lawyer):**
- Whether BOTA collecting deposits and splitting them to providers counts as payment aggregation that needs a National Bank of Ethiopia licence, or whether Chapa's licence covers it.
- What Chapa needs from each provider to open a subaccount (trade licence? TIN?). If it's a trade licence, that conflicts with the open-listing decision.
- Settlement timing to providers, and Chapa's current fees.
- Personal data law (Proclamation 1321/2024) and whether data must be hosted in Ethiopia: this decides the hosting step.

**Network and devices:** cheap Androids and slow or expensive data. Keep images small (already capped and re-encoded), keep the app light, and make every booking action safe to retry (already true for creation, needed for payment).

**SMS:** OTP needs a real local SMS provider before launch; delivery delays are common, so keep the resend timer and consider telling users when SMS is slow.

**Trust and disputes:** a clear cancellation policy on every profile, a reference code people can read out, and a support contact (still missing: `support_config.dart` has no email yet).

---

## 6. Revised roadmap (section F)

I changed the order: capacity and job scheduling come before payments, and payments start with the fee only.

### Phase 0: close the gaps in what exists (1–2 days)
- Background job runner (one in-process scheduler with a database lock, so two servers don't double-send).
- PENDING requests expire (e.g. after 24 hours or 2 hours before start, whichever is first) → new `EXPIRED` status; decline stored as `DECLINED`.
- Bayesian rating sort.
- Remove the duplicate opening-hours columns.
- **Done when:** tests show an unanswered request frees its slot after expiry; a declined booking shows "declined", not "cancelled"; a 1-review 5★ business ranks below a 200-review 4.8★ one.

### Phase 1: core marketplace complete (3–4 days)
- **Capacity**: a business sets how many customers it can serve at once (chairs). Bookings get a seat number; the database overlap rule becomes per seat, so double booking stays impossible at the database level.
- Browse without an account; OTP only at booking; name is the only question.
- Reminders 24 h and 2 h before, sent once each.
- Push notifications (Firebase).
- Cancellation policy text on profiles.
- **Done when:** 3 concurrent requests for the same time at a 2-chair shop produce exactly 2 bookings (concurrency test); a guest can go from opening the app to a booking with one OTP; reminder tests prove no duplicates after a restart.

### Phase 2: booking-fee payments (3 days)
- `payments` table separate from bookings; `AWAITING_PAYMENT` status that holds the slot for 15 minutes.
- Chapa initialize, signed webhook + verify call, idempotent by transaction reference, refunds, nightly reconciliation, admin payment view.
- Fee amount and "fee = 0" switch as admin settings.
- **Done when:** tests cover paid, failed, expired, duplicate webhook, forged webhook, payment-after-expiry (auto refund), provider cancel (refund), no-show (no refund); a real test-mode payment works on the phone.

### Phase 3: growth and launch (3 days)
- Share link with a small web page and app deep link; QR code; `source` on bookings.
- Real SMS; hosting with HTTPS, backups with a tested restore, monitoring of failed payments and failed sends.
- Amharic for the core journey (needs a translator's strings).
- "Send feedback" form and admin list; review reporting.
- **Done when:** a link opened on a phone without the app shows the business and leads to install; a restore from backup works; the whole booking journey works in Amharic.

### Phase 4: UI/UX from scratch, then store submission
As already agreed.

### Phase 5: after launch, driven by real use
Provider deposits with commission (only after the legal and Chapa answers), group booking, referrals, loyalty, provider promotions, distance search, staff calendars.

**On the deadline:** Phases 0–3 are about 10–12 working days of building. With UI/UX and the Mac, **2026-12-23 is very tight**. If the date is fixed, the cuts I'd make, in order: push (keep SMS reminders), QR, feedback form, then Amharic beyond the booking flow.

---

## 7. Architectural risks (section G)

| Risk | Detail | Mitigation |
|---|---|---|
| Capacity migration | Changing the overlap rule on a live table | Do it now, before launch and real data |
| Booking concurrency | Already strong; capacity must keep it in the database, not in app code | Per-seat exclusion constraint + concurrency test |
| Payment consistency | Webhook arriving twice, late, forged, or never | Hold-then-pay, verify call, idempotency, reconciliation |
| Jobs | No scheduler yet; two server copies would double-send | Database lock per job run |
| Security | Strong for the size: ownership checks, audit, upload guard, rate limits | Add webhook signature tests; rate-limit OTP per phone (check current limits under real SMS cost) |
| Test gaps | Some app wiring (avatar tap, photo buttons) untested; no end-to-end test against a real server | Add one end-to-end journey test in Phase 3 |
| Scale | One Postgres, one server: fine for the first thousands of bookings a day | No action now |
| Production | No host, HTTPS, backups, monitoring or real SMS | Phase 3 |

---

## 8. Final recommendation (section H)

1. **Scope:** appointment booking for businesses customers visit, starting with hair, beauty, nails and spa in one part of Addis.
2. **Keep:** everything already built; instant/approval modes; verified reviews; open listing.
3. **Remove (for now):** feedback voting, multiple gateways, full upfront payment, home-service categories.
4. **Postpone:** provider deposits and commission, group booking, referrals, loyalty, provider promotions, distance search, staff calendars.
5. **Missing from the spec:** **capacity (chairs)**, request expiry, browse-without-account is in the spec but not the code, and the app-ID/name decision before submission.
6. **Launch category strategy:** one category family, one area, providers signed up by hand, launched into Genna and Timket.
7. **Payment architecture:** one gateway (Chapa) behind an interface; a BOTA-only booking fee; payment state separate from booking state; slot held while paying; webhook signature + verify call; idempotent by transaction reference; automatic refunds; nightly reconciliation. Deposits to providers only after legal and Chapa confirmation.
8. **Technical roadmap:** Phase 0 → 1 → 2 → 3 above, then UI/UX, then submission.
9. **Top five risks:**
   1. Salons can't use it if only one customer can book at a time.
   2. Collecting provider money without a clear legal basis.
   3. SMS OTP delivery and cost.
   4. The deadline forcing untested payments into the release.
   5. English-only text in a market that expects Amharic.
10. **Is the codebase a good foundation?** Yes. The hard parts (database-enforced rules, idempotency, audit, snapshots, upload safety) are done properly and tested. What's missing is product scope, not a rebuild.

**Decisions needed from you before I build:**
- Launch payment model: BOTA booking fee only (my recommendation), or deposits with commission.
- Capacity in Phase 1: yes or no.
- The real deadline: 2026-12-23, or a later date.
- The final name (BOTA?) before the app ID is set for the stores.
