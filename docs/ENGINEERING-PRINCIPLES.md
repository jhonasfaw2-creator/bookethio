# Engineering principles: what we copy from the big booking platforms

**The rule:**
- Every engineering decision in BOTA is backed by a real reference: open-source code, official docs, or published engineering writing from companies running booking or payment systems at scale.
- Each source below was checked to exist.
- When no public source exists, we say so instead of guessing.

**Our filter:**
- We copy the decisions that work at **any** size.
- We skip the ones that only pay off at millions of users. Those cost weeks we don't have, and money we don't need to spend.

## Where we look

| Kind | Examples | What it gives us |
|---|---|---|
| Open-source booking platforms | [Cal.com](https://github.com/calcom/cal.com), [Easy!Appointments](https://github.com/alextselegidis/easyappointments) | Real booking code we can read line by line |
| Engineering blogs | Stripe, Airbnb, Shopify, Uber, Booking.com | Why they chose an approach, and what went wrong first |
| Official docs | PostgreSQL, Stripe API, Booking.com policies | Exact behaviour and rules |

Big booking companies (Booking.com, Airbnb, Booksy, Fresha) **do not publish their booking code**. Their blogs, policies and help centres are the public record of their decisions.

## Decisions

### 1. One well-organised server, not microservices: ✅ done
- **What the big ones did:**
  - Shopify kept one codebase and enforced boundaries between components (a "modular monolith").
  - They ruled out microservices because of the complexity of distributed systems.
- **Sources:**
  - [Shopify Engineering: Deconstructing the Monolith](https://shopify.engineering/deconstructing-monolith-designing-software-maximizes-developer-productivity)
  - [InfoQ summary](https://www.infoq.com/news/2019/07/shopify-modular-monolith)
- **BOTA:**
  - One Fastify server with modules (`auth`, `providers`, `bookings`, `notifications`).
  - Each module has its own routes, rules and schemas.

### 2. The database refuses double bookings: ✅ done
- **The technique:**
  - A PostgreSQL exclusion constraint on (business, time range), using `btree_gist`.
  - `'[)'` ranges, so back-to-back bookings don't clash.
  - Cancelled rows are left out of the check.
- **Sources:**
  - [Django's PostgreSQL constraints docs](https://docs.djangoproject.com/en/5.2/ref/contrib/postgres/constraints/) show this exact reservation pattern.
  - [A community reference](https://gist.github.com/rcanepa/53eb6a3b0e3b5269ded5) shows the same pattern for room bookings.
- **Compared with Cal.com:**
  - Cal.com's [blog](https://cal.com/blog/double-booking) describes checking availability before confirming.
  - A public pull request fixed a case where reschedules skipped that check.
  - That is the weakness of app-level checks. Ours can't be skipped, because the database enforces it.
- **BOTA:** `bookings_no_overlap` in `backend/drizzle/0005_bookings_no_overlap.sql`. Proven by a test where two people book the same slot at the same moment.

### 3. Idempotency keys on actions that create things: ✅ done
- **The problem:**
  - On a weak network the app may send "book" twice.
  - Today the second copy returns `SLOT_TAKEN` to the very person whose booking worked.
  - With payments, a repeat could charge twice.
- **What the big ones did:**
  - Stripe accepts an `Idempotency-Key` header on every POST. It saves the first response for that key and replays it on retries.
  - Airbnb built a shared idempotency library (Orpheus) for its payment services, to avoid double charges and payouts.
- **Sources:**
  - [Stripe: Designing robust and predictable APIs with idempotency](https://stripe.com/blog/idempotency)
  - [Stripe API docs](https://docs.stripe.com/api/idempotent_requests)
  - [Implementing Stripe-like idempotency keys in Postgres](https://brandur.org/idempotency-keys), by the Stripe engineer who wrote the Stripe post
  - [Airbnb: Avoiding Double Payments in a Distributed Payments System](https://medium.com/airbnb-engineering/avoiding-double-payments-in-a-distributed-payments-system-2981f6b070bb)
- **BOTA:**
  - `withIdempotency()` in `backend/src/lib/idempotency.ts`; `Idempotency-Key` on `POST /bookings`.
  - The app sends one key per attempt (`app/lib/services/idempotency_key.dart`) and keeps it only after a lost connection.
  - **Where we differ on purpose:**
    - Our booking is one database transaction, so a parallel duplicate waits and replays instead of getting brandur.org's 409 "in progress".
    - Failed attempts are not saved, because they created nothing.

### 4. Reminders before the appointment: ✅ done (built as decision 21)
- **What the big ones did:**
  - Fresha sends up to three automated reminders ahead of an appointment.
  - Booksy claims reminders cut no-shows by up to 70%. That is vendor marketing with no study given. Independent-looking figures across vendors cluster around 30–40%.
- **Sources:**
  - [Fresha help centre: automated messages](https://www.fresha.com/help-center/knowledge-base/marketing/125-automated-messages-overview)
  - [Booksy: appointment reminders](https://biz.booksy.com/blog/appointment-reminders-help-you-cut-no-shows)
- **Built:** reminders 24 hours and 2 hours before, in the app and by SMS. Together with the deposit, this is our answer to no-shows.

### 5. Only people who really booked can review: ✅ done (built as decision 14)
- **What the big ones did:**
  - Booking.com lets only customers who booked through it write a review, after the stay.
  - It removes reviews from guests who cancelled and never came.
- **Source:** [Booking.com content guidelines](https://www.booking.com/content-moderation-policy/content-guidelines.en-gb.html)
- **Plan:**
  - A review is allowed only on a booking marked `COMPLETED`, by the account that made it.
  - `NO_SHOW` and `CANCELLED` bookings can't be reviewed.

### 6. Built for weak networks and older phones: 🟡 retries done; caching and image loading are checked in the UI/UX redesign
- **What the big ones did:**
  - Uber built Uber Lite for older Android phones and unreliable connections.
  - It was about 5 MB, maps were only shown on request, and it learned frequent destinations to save typing.
- **Sources:**
  - [Uber Engineering: Engineering Uber Lite](https://eng.uber.com/blog/engineering-uber-lite/)
  - [CNBC launch report](https://www.cnbc.com/2018/06/12/uber-5mb-lite-app-for-emerging-market-users-pilots-in-india.html)
- **Plan:**
  - Small responses.
  - Retries with the same idempotency key (decision 3).
  - Cache the categories and the provider list.
  - Don't load images until they're needed.

### 7. Admin access is denied by default: ✅ done
- **What the guidance says:** an application "should be configured to deny access by default" and must "force all requests to go through access control checks".
- **Sources:**
  - [OWASP Authorization Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Authorization_Cheat_Sheet.html)
  - [OWASP Developer Guide: access controls](https://devguide.owasp.org/04-design/02-web-app-checklist/07-access-controls)
- **What we did:**
  - Every `/admin/*` route checks for the admin role, read fresh from the database on each request.
  - A test calls all 10 admin routes as nobody, a customer, a provider and a former admin, and expects each to be refused.
  - Making someone an admin is a server command, never an API call.

### 8. Every admin action is recorded, and the record can't be changed: ✅ done
- **What the guidance says:**
  - Log "use of systems administrative privileges ... including all actions by those users".
  - Audit trails need "integrity controls to prevent tampering or deletion, such as append-only database tables".
- **Sources:**
  - [OWASP Logging Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Logging_Cheat_Sheet.html)
  - [OWASP Top 10 2025, A09 Security Logging & Alerting Failures](https://owasp.org/Top10/2025/A09_2025-Security_Logging_and_Alerting_Failures/)
- **What we did:**
  - `admin_audit_log` is written in the same transaction as the change, so there's never a change without its record.
  - A database trigger refuses any edit or delete of a log row.

### 9. Suspending an account ends its sessions at once: ✅ done
- **What the big ones did:** in Cal.com, a locked user "cannot log in even with the correct password until an admin unlocks the account". OWASP says sessions must be renewed or ended when access changes.
- **Sources:**
  - [Cal.com help: account lockout](https://cal.com/help/security/account-lockout.md)
  - [OWASP Session Management Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Session_Management_Cheat_Sheet.html)
- **What we did:** suspending bumps the user's token version (old access tokens stop working) and revokes their refresh tokens. They can sign in again only after an admin restores them.

### 10. An expired login renews itself, once: ✅ done
- **What the big ones did:**
  - Supabase's open-source auth client runs only one token renewal at a time. Every request that expires meanwhile shares it (`refreshingDeferred` in `_callRefreshToken`).
  - It signs the user out only when the server refuses the renewal, never when the network drops.
- **Why it matters:** the server uses refresh-token rotation (RFC 9700 §4.14.2). A second, parallel renewal would present a used token, and the server would end the session as a suspected theft.
- **Sources:**
  - [Supabase auth-js `GoTrueClient.ts`](https://github.com/supabase/supabase-js/blob/master/packages/core/auth-js/src/GoTrueClient.ts)
  - [RFC 9700, OAuth 2.0 Security Best Current Practice, §4.14.2](https://www.rfc-editor.org/rfc/rfc9700.html)
- **What we did:**
  - The app renews once, shares that renewal and repeats the request once.
  - A refused renewal or a disabled account returns the user to the welcome screen with the reason.
  - A dropped connection keeps them signed in.

### 11. One privacy policy, reachable in the app and from both stores: ✅ done
- **What the stores require:**
  - Apple: "a link to your privacy policy is required for all apps", in App Store Connect and inside the app (App Review Guideline 5.1.1).
  - Google Play: "a comprehensive privacy policy accessible within the app and linked in the Play Console".
- **Sources:**
  - [Apple: App Review](https://developer.apple.com/distribute/app-review)
  - [Google Play: User Data policy](https://support.google.com/googleplay/android-developer/answer/10144311)
- **What we did:**
  - The backend serves `/legal/privacy` and `/legal/terms` from `backend/legal/*.md`.
  - The app opens those same pages, so the store listings and the app always show one text.
  - The texts are first drafts: BookEthio, Addis Ababa, 13+. They still need the support email and a legal review before launch.

### 12. Where personal data is stored: ⚠️ decide before hosting (Phase 4)
- **What the law says:** Ethiopia's Personal Data Protection Proclamation No. 1321/2024 (in force since July 2024) is reported to require personal data collected in Ethiopia to be stored on servers in Ethiopia. Transfers abroad are restricted.
- **Sources:**
  - [Michalsons: the Ethiopian data protection law](https://www.michalsons.com/blog/the-ethiopian-data-protection-law/75488)
  - [Mondaq: compliance guide to Proclamation 1321/2024](https://www.mondaq.com/privacy-protection/1766200/ethiopian-personal-data-protection-law-proclamation-13212024-business-compliance-guide)
  - These are law-firm summaries; the official gazette text wasn't found online.
- **Plan:**
  - Confirm with a lawyer before choosing a host.
  - Prefer a host with servers in Ethiopia (for example Ethio Telecom or a local data centre), or get advice on the exceptions.

### 13. Account deletion: in the app and on the web ✅
- **What the stores require:**
  - Apple: an app that lets people create an account must let them start deleting it inside the app. It doesn't have to be instant, and sending people to phone or email support isn't allowed.
  - Google Play: the same in-app path, plus a web page outside the app where people can ask for deletion. The page link goes in the Play Console. Freezing or disabling an account doesn't count.
- **Sources:**
  - [Apple: App Review Guideline 5.1.1(v), account deletion](https://developer.apple.com/help/app-review/guideline-reference/5-1-1-account-deletion)
  - [Apple: Offering account deletion in your app](https://developer.apple.com/support/offering-account-deletion-in-your-app)
  - [Google Play: account deletion requirements](https://support.google.com/googleplay/android-developer/answer/13327111?hl=en)
- **What we did:**
  - `DELETE /auth/account` erases the person's name, phone and photo, ends every session, deletes their notifications and settings, and cancels upcoming bookings.
  - Past bookings stay as business records without the person's name, phone or notes. The privacy policy says so.
  - A business owner's business is suspended, and customers with upcoming visits get a notification.
  - The phone number is freed, so the person can sign up again as somebody new.
  - Admins can't delete themselves from the app, so the last admin can't be lost by accident.
  - The app asks people to type DELETE before it deletes, the same check GitHub uses before deleting a repository.
  - `/legal/delete-account` is the web page for the Play Console.

### 14. Reviews: only real customers, after a real visit ✅
- **The rule:** only the customer of a completed booking can review it, once, within 30 days. The business can reply once, in public. Businesses can't choose who gets asked.
- **Sources:**
  - [Fresha: how clients leave reviews](https://www.fresha.com/help-center/knowledge-base/clients/102378-client-reviews-overview) (completed appointments only, one per appointment, 30 days)
  - [Fresha review policy](https://terms.fresha.com/review-policy) (no filtering who is asked)
  - [Airbnb: how reviews work](https://www.airbnb.com/help/article/13) (30 days after a service; public responses)
- **What we did:**
  - A `reviews` table with one row per booking (a unique key) and a 1–5 check in the database.
  - The business's average and count are recomputed in the same transaction as each review.
  - Reviewers are shown as "Selam T.", never with a phone number.
  - Deleting an account deletes its reviews and corrects the ratings.
- **Not yet:** editing a review (Fresha allows 7 days), reporting a review.

### 15. Photo uploads: re-encode everything, keep nothing hidden ✅
- **The rules (OWASP):** don't trust the file name or Content-Type, use names the app generates, limit the size, and enforce limits in more than one layer.
- **Sources:**
  - [OWASP File Upload Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/File_Upload_Cheat_Sheet.html)
  - [sharp](https://sharp.pixelplumbing.com/), the image library used by many Node services; output carries no EXIF unless asked
- **What we did:**
  - Every upload is decoded and re-encoded as WebP with sharp. A file that isn't really an image fails to decode and is refused, and the new file carries no camera data (GPS position, phone model).
  - Sizes are cut for mobile data: 512 px profile photos, 1600 px business photos. The phone also shrinks before sending.
  - Random 32-character names, a 10 MB limit, one file per request, up to 8 gallery photos.
  - Old files are removed when replaced, and a person's photo when the account is deleted.
  - Photos can only be set through the upload routes. An earlier version also accepted photo addresses in profile and business edits. That would have let someone claim another person's file and get it deleted. Fixed, with a regression test.
  - Storage sits behind `PhotoStore`: disk now (a Docker volume), cloud storage once hosting is chosen (decision 12).

### 16. Unanswered requests expire after 24 hours ✅
- **The rule (Airbnb):** a host has 24 hours to accept or decline a request; after that it expires, no booking is made, and the guest is free to book elsewhere.
- **Sources:**
  - [Airbnb: what happens if a request is declined or expires](https://www.airbnb.com/help/article/315)
  - [Airbnb: respond to a request](https://www.airbnb.com/help/article/28)
- **What we did:**
  - Each request stores `respond_by`: 24 hours after it was made, or its start time if that comes sooner. Moving a request gives the provider a fresh 24 hours.
  - Every minute the server expires overdue requests (new status `EXPIRED`), which frees the slot, and tells the customer.
  - A request past its time can't be accepted (409 `REQUEST_EXPIRED`).
  - Declining is its own status, `DECLINED`, instead of "cancelled by provider". Older app builds that send `CANCELLED` for a request are still understood.

### 17. Background jobs inside the server ✅
- **The rule:** don't add a job queue before it's needed. A job must be safe to run twice or on two servers at once.
- **Sources:**
  - [PostgreSQL: Read Committed re-checks the WHERE condition on a row another update just changed](https://www.postgresql.org/docs/current/transaction-iso.html)
- **What we did:**
  - A small timer in the server process runs each job at start and every minute, never overlapping itself, and logs failures without stopping. Shutdown waits for the run in progress.
  - The expiry job is a single `UPDATE … WHERE status = 'PENDING' … RETURNING`. If two servers run it together, Postgres makes the second skip rows the first already changed, so each customer is told exactly once (tested).
  - Reminders (Phase 1) will use the same timer.

### 18. Rating sort: a Bayesian average ✅
- **The rule:** don't sort by the raw average. Pull each rating toward the average of all ratings, strongly when there are few reviews and barely when there are many.
- **Sources:**
  - [Evan Miller: How Not To Sort By Average Rating](https://www.evanmiller.org/how-not-to-sort-by-average-rating.html)
  - [Evan Miller: Bayesian Average Ratings](https://evanmiller.org/bayesian-average-ratings.html)
  - [Algolia: Bayesian average for custom ranking](https://www.algolia.com/doc/guides/managing-results/must-do/custom-ranking/how-to/bayesian-average/)
- **What we did:**
  - Score = (5 × average of all reviews + rating × review count) ÷ (5 + review count). One 5-star review now ranks below 200 reviews at 4.8 (tested).
  - Businesses with no reviews come after every reviewed one in this sort, so a brand-new listing doesn't jump above an established one.

### 19. Opening hours have one source ✅
- **The rule:** store each fact once. Two copies of opening hours could disagree: the profile showed one, the bookable times came from the other.
- **What we did:**
  - Removed the business's own open and close hours. Everything comes from the weekly hours (with breaks and days off).
  - Profiles show today's hours, or "closed" on a closed day or day off. The provider's own view shows the week's earliest opening and latest closing.
  - The app edits hours in one place only (Business → Opening hours).

### 20. Chair count: the database still prevents double booking ✅
- **The rule (PostgreSQL docs):** a booking system keeps resources from being double-booked with an exclusion constraint on (resource, time range), the official room-reservation example.
- **Sources:**
  - [PostgreSQL: constraints on ranges (room reservation example)](https://www.postgresql.org/docs/current/rangetypes.html#RANGETYPES-CONSTRAINT)
- **What we did:**
  - Each business sets how many customers it serves at the same time (1 to 50 chairs, bays or staff; default 1, which keeps the old behaviour).
  - Each booking holds a chair number. The no-overlap rule now applies per chair, so the database, not app code, still guarantees no chair is booked twice.
  - A booking takes the lowest free chair. If someone takes that chair at the same instant, it retries the next free one (a savepoint per try), so three people tapping the same time at a two-chair shop get exactly two bookings (tested, repeated).
  - A time shows as free while at least one chair is free for the whole service. Lowering the chair count keeps existing bookings.
- **Not yet:** choosing a specific staff member. That needs staff calendars (after launch).

### 21. Reminders: store when each is due, claim it once ✅
- **The rule (Fresha, Sidekiq scheduled jobs):** booking platforms send up to a few reminders at set times before the appointment (Fresha: two by default, up to three). A scheduled job stores its due time and is claimed by one worker. Our own addition: a reminder whose moment had already passed when the booking was made is skipped, so nobody is reminded of something they just booked.
- **Sources:**
  - [Fresha: send appointment reminders](https://www.fresha.com/help-center/knowledge-base/calendar/167-send-appointment-reminders)
  - [Sidekiq: scheduled jobs](https://github.com/sidekiq/sidekiq/wiki/Scheduled-Jobs)
  - [PostgreSQL: UPDATE re-checks the WHERE after a concurrent update (READ COMMITTED)](https://www.postgresql.org/docs/current/transaction-iso.html#XACT-READ-COMMITTED)
- **What we did:**
  - Each booking stores when its 24-hour and 2-hour reminders are due, set when it is made or moved; a time already past is left empty.
  - The job empties the due time in the same UPDATE that claims it, so each reminder goes out at most once, after a restart or with two servers.
  - Only confirmed bookings are reminded. A request accepted late skips what came due while it waited. The 24-hour reminder is never sent in the last 2 hours, so after downtime a customer gets one reminder, not two.
  - In-app for the account holder, SMS for the person coming. The SMS is sent after the commit and never retried: a missed reminder is better than a double one.

### 22. Push notifications: a transactional outbox ✅
- **The rule (microservices.io, Firebase docs):** a message about a database change is written in the same transaction as the change and sent afterwards by a relay, so it is never sent for a change that rolled back. Firebase says to delete tokens it answers UNREGISTERED (404) or INVALID_ARGUMENT (400), the latter only when the payload is known to be valid (ours is fixed).
- **Sources:**
  - [Transactional outbox pattern (Chris Richardson)](https://microservices.io/patterns/data/transactional-outbox.html)
  - [Firebase: send messages with the HTTP v1 API](https://firebase.google.com/docs/cloud-messaging/send-message)
  - [Firebase: best practices for token management](https://firebase.google.com/docs/cloud-messaging/manage-tokens)
  - [PostgreSQL: SELECT … FOR UPDATE SKIP LOCKED](https://www.postgresql.org/docs/current/sql-select.html#SQL-FOR-UPDATE-SHARE)
- **What we did:**
  - The in-app notification row is the outbox. A job every 5 seconds claims waiting rows with SKIP LOCKED and pushes them to the person's phones.
  - A phone's token belongs to one account; signing in elsewhere moves it. Dead tokens are deleted. Notifications older than an hour are not pushed late.
  - Push is off until a Firebase service-account key is configured; nothing else depends on it.

### 23. Browse first, sign in only to book ✅
- **The rule (Baymard Institute):** forcing an account loses people: 18% of US shoppers in Baymard's survey abandoned an order because they didn't want to create an account. Ask for it at the moment it is needed, and ask for as little as possible.
- **Sources:**
  - [Baymard: make guest checkout prominent](https://baymard.com/blog/make-guest-checkout-prominent)
  - [Baymard: current state of checkout UX](https://baymard.com/blog/current-state-of-checkout-ux)
- **What we did:**
  - The app opens straight to Home. Sign-in is asked for only at Continue after choosing a time, the Bookings tab, notifications and List your business, and returns to the same place.
  - Phone, one code, and for a new account only the name. Everyone starts as a customer; a business is added from List your business.

### 24. Deposits set by the business, kept on a late cancel or no-show ✅
- **The rule (Booksy No-Show Protection, Fresha payment policies):** the business chooses how much is paid upfront (a percentage or the full price, per service if it wants). A client who cancels inside the business's window, or doesn't come, loses it; earlier, it is returned. Booksy's own figure: 20% fewer cancellations a month after turning it on (company data).
- **Sources:**
  - [Booksy: No-Show Protection](https://biz.booksy.com/en-us/features/no-show-protection)
  - [Booksy: deposits vs cancellation fees](https://support.booksy.com/hc/en-gb/articles/16487431553810-What-is-the-difference-between-Deposits-and-Cancellation-Fees)
  - [Fresha: payment policies overview](https://www.fresha.com/help-center/knowledge-base/payments/613-payments-policies-overview)
  - [Fresha: charge no-show and cancellation fees](https://www.fresha.com/help-center/knowledge-base/payments/617-charge-no-show-and-cancellation-fees)
- **What we do (approved 2026-12-11):**
  - The business sets a deposit: a percentage, a fixed amount, or the full price. BOTA's minimum is 10% and at least ETB 50 (never more than the price).
  - Paid means confirmed: the customer only sees free times, so there is no accept step for paid bookings.
  - Customer cancels before the window (24 h unless the business changes it): deposit back, less the payment company's fee; or one free move instead. Inside the window, or no-show: kept.
  - The business marks a no-show 15 minutes after the start and can use the time. The business cancels: the customer gets everything back.
  - BOTA keeps 10% of each deposit; the rest is the business's.

### 25. Paying: hold the time, confirm from webhook and from the return, only once ✅
- **The rule (Stripe):** a checkout holds limited stock and releases it when the session expires. Fulfil from the webhook (required, the customer may never come back) and also from the return page (faster), with a fulfilment that is safe to run twice or at once. Every payment-creating request carries an idempotency key so a retry never charges twice; Chapa v2 requires one.
- **Sources:**
  - [Stripe: manage limited inventory with Checkout](https://docs.stripe.com/payments/checkout/managing-limited-inventory)
  - [Stripe: fulfill orders](https://docs.stripe.com/checkout/fulfillment)
  - [Chapa v2: accept payments (Idempotency-Key, integer cents)](https://docs.chapa.global/docs/v2/integrations/accept-payment)
  - [Chapa v2: verify a payment](https://docs.chapa.global/docs/v2/integrations/verify-payment)
  - [Chapa v2: webhooks (HMAC-SHA256 of the raw body)](https://docs.chapa.global/docs/v2/integrations/webhooks)
- **What we do:**
  - Booking a paid time holds it for 15 minutes as AWAITING_PAYMENT; the database's no-overlap rule counts it, so nobody else can take it.
  - A webhook is never trusted on its own: it only makes us ask the payment company (verify), and only SUCCESS with the right amount confirms. The app's return and a job every minute ask too, so a lost webhook (or no public address in development) doesn't lose a booking.
  - Confirming locks the payment row: twice or at the same moment, it confirms once. A payment that lands after the hold ended confirms if the time is still free, otherwise it is refunded automatically. A second payment for the same booking is refunded.
  - Refunds are written in the same transaction as the cancel and sent afterwards by a job with the refund's own id as its idempotency key (the outbox of decision 22).

### 26. Two payment companies behind one interface 🟡 Chapa done; telebirr direct postponed
- **The rule:** one small interface (start checkout, verify, refund) with one implementation per company, so the booking rules never depend on which company took the money.
- **Sources:**
  - [Chapa v2: split payments to a subaccount](https://docs.chapa.global/docs/v2/integrations/split-payment)
  - [Chapa v2: refunds](https://docs.chapa.global/docs/v2/refunds/refunds)
  - [telebirr H5 checkout, community library (official guide is behind Ethio Telecom's portal login)](https://github.com/MelakuDemeke/telebirr-js)
- **What we do:**
  - Chapa v2: the business's share goes straight to its own bank account as a split at checkout, so BOTA never holds it.
  - telebirr direct: everything lands in BOTA's merchant account, so BOTA records what it owes each business and pays out. To be checked against Ethio Telecom's official H5 guide when the merchant account exists.
  - A mock company with its own pay/fail page, for development and tests only; refused in production.

### 27. Chapa API v2: split checkout, signed webhooks checked against the API ✅
- **The rule:** money moves on Chapa's word only. Every webhook, callback and return is a nudge to ask Chapa's verify API. Nothing in a request body is trusted beyond the reference.
- **Sources:**
  - [Chapa v2: accept payments (hosted checkout, cents, Idempotency-Key, reference in the checkout URL)](https://docs.chapa.global/docs/v2/integrations/accept-payment)
  - [Chapa v2: verify (by Chapa's reference or ours)](https://docs.chapa.global/docs/v2/integrations/verify-payment)
  - [Chapa v2: webhooks (`x-chapa-signature` = HMAC-SHA256 of the raw body; duplicates and out-of-order events happen)](https://docs.chapa.global/docs/v2/integrations/webhooks)
  - [Chapa v2: split payments and subaccounts (`flat` split_value = cents the subaccount receives)](https://docs.chapa.global/docs/v2/integrations/split-payment), [create subaccount](https://docs.chapa.global/docs/v2/subaccounts/create-subaccount)
  - [Chapa v2: refunds start PENDING; refund verify](https://docs.chapa.global/docs/v2/refunds/verify-refund)
  - [Stripe: webhook events can be duplicated; make handling idempotent](https://docs.stripe.com/webhooks#handle-duplicate-events)
- **What we do:**
  - A business adds a bank or wallet (Chapa's bank list). It is registered once as a Chapa subaccount. Each checkout splits the business's 90% straight to it (`flat`, in cents); BOTA keeps 10%. With no account set up, BOTA receives it all and owes the business (paid out with the telebirr ledger).
  - The webhook keeps the raw body, checks the signature in constant time, ignores the other mode (test/live), then verifies by our reference. Replays change nothing, because confirming is once per payment (decision 25), so no event table is needed.
  - Money that arrives after a payment was marked failed still confirms the booking, or is refunded.
  - Refunds are sent once (idempotency key = refund id). Chapa's PENDING is checked by a job and by the refund webhook. Still unfinished after 14 days: a person looks.
  - Startup refuses a malformed key, a key without a webhook secret, a non-https public address, and a test key in production.
- **Seen in Chapa test mode (2026-12-11):**
  - The customer pays Chapa's fee on top. Verify's `amount` = deposit + `service_fee`, so we accept either amount and record a fee only when it came out of the deposit.
  - Chapa's own reference differs from the last part of the checkout link. We switch to the verified `chapa_reference` before any refund.
  - A split payment can be refunded: an ETB 50 refund finished at once (SUCCESS), and the payment then reads `PARTIALLY_REFUNDED`, which we still treat as paid.
  - So when the customer isn't at fault (business cancels, double or late payment), we refund the deposit plus the fee they paid on top, and BOTA bears the fee (decision 24). On the customer's own early cancel, the deposit comes back and the fee stays with Chapa.
- **To confirm in Chapa test mode before launch** (the docs don't say):
  - Whose Chapa balance a refund of a split payment comes from (check the dashboard).
  - What Chapa sends to `callback_url`. We accept it as a GET nudge.
  - The customer phone format. We don't send the phone yet.

### 28. Admin for money: failed refunds, no-show disputes, what BOTA owes ✅
- **The rule:** any money the app can't settle by itself goes to a person, and every action a person takes is audited in the same transaction (decision 17's audit log).
- **Sources:**
  - [Stripe: how disputes work (customer disputes, merchant answers with evidence in 7–21 days, the issuer decides; the whole thing takes 2–3 months)](https://docs.stripe.com/disputes/how-disputes-work)
  - [Stripe: responding to disputes (one response, miss the deadline and you lose)](https://docs.stripe.com/disputes/responding)
  - [Fresha: no-show and cancellation fees ("a notification is always sent"; "a no-show fee cannot be reversed once it has been charged")](https://www.fresha.com/help-center/knowledge-base/payments/617-charge-no-show-and-cancellation-fees)
- **What we do:**
  - A paid no-show tells the customer at once (Fresha sends a notification too). Unlike Fresha, BOTA lets the customer dispute it once, within 24 hours, with a reason. The business is told. A card chargeback takes months; a quick in-app path keeps customers from going to their bank.
  - An admin decides. Refunding returns everything paid, fee included, as for a business cancel. Both sides get the admin's note either way.
  - A refund the company refused or never finished can be tried again (asked about again if the company took it, otherwise sent again) or settled by hand with a note (a bank or telebirr transfer).
  - For businesses without a Chapa subaccount, BOTA holds the deposit. It is owed once the visit is done, the customer cancelled late, or a no-show's dispute day passed (or the dispute went the business's way). Until then it shows as on hold. Owed = kept deposits less BOTA's 10% and the company's fee, less payouts recorded by an admin. A payout over what is owed is refused, and the business is told when money is sent.
- **Not done:** paying businesses automatically (Chapa transfers API) waits for live keys.

### 29. Share links and QR codes: one web page per business that opens the app ✅
- **The rule:** a business's link works for everyone. Without the app it is a normal web page; with the app, Android opens the app straight away.
- **Sources:**
  - [Android: verify App Links (the system reads `https://<host>/.well-known/assetlinks.json`; changes can take up to seven days to reach phones on Android 15+)](https://developer.android.com/training/app-links/verify-android-applinks)
  - [Flutter: deep linking (built in on Android, iOS and web; turn `flutter_deeplinking_enabled` off when a plugin handles links)](https://docs.flutter.dev/ui/navigation/deep-linking)
  - [The Open Graph protocol (`og:title`, `og:type`, `og:image`, `og:url`; `og:description` recommended)](https://ogp.me/)
  - [Fresha: create direct links to a business's booking pages](https://www.fresha.com/help-center/knowledge-base/online-presence/101325-create-direct-links)
  - Packages: [app_links](https://pub.dev/packages/app_links), [qr_flutter](https://pub.dev/packages/qr_flutter), [share_plus](https://pub.dev/packages/share_plus) (all verified publishers on pub.dev)
- **What we do:**
  - Each business already has a permanent, readable slug (`abebe-barber`). Its link is `<public address>/b/<slug>`, shown to the owner as `shareUrl` along with a QR code to print.
  - The page shows the services, prices and deposits, with Open Graph tags so Telegram, WhatsApp and Facebook show a preview. Every text the owner wrote is HTML-escaped.
  - "Book in the BOTA app" uses the app's own scheme `bota://b/<slug>`; the app opens that business. `/providers/by-slug/:slug` gives the app the business.
  - `/.well-known/assetlinks.json` is served once `ANDROID_CERT_SHA256` is set (the release signing key's fingerprint), so the https link itself opens the app.
- **Not done yet:** iOS universal links (Apple's page didn't load for checking; done with the iOS build), and the store link goes live with the Play Store listing.

### 30. Real SMS: AfroMessage or GeezSMS behind one sender ✅
- **The rule:** BOTA makes and checks its own login codes (hashed, 5 minutes, decision 6); the SMS company only delivers text. Switching companies is one setting, and a failed send never locks a person out.
- **Sources:**
  - AfroMessage developer docs (afromessage.com/developers; the page is built by JavaScript, read from its own bundle): `GET https://api.afromessage.com/api/send` with `Authorization: Bearer <token>`; `from` = identifier id, `sender` = a verified sender name, `to`, `message`, `callback`; the answer's `acknowledge` is `success` or `error`.
  - [GeezSMS API (Postman, linked from geezsms.com)](https://documenter.getpostman.com/view/11254016/TzK2YZ2J): `POST https://api.geezsms.com/api/v1/sms/send` with `token`, `phone` ("must start with 2519"), `msg` ("less than 335 characters", Unicode), optional `shortcode_id`.
- **What we do:**
  - `SMS_PROVIDER=afromessage|geezsms` with its token (and AfroMessage's sender name); startup refuses a missing one, and production refuses mock.
  - Numbers go as 2519… without the plus. Each call times out after 10 s. Errors never contain the token, the code or the full number.
  - If the send fails, the code is deleted and the app gets `502 SMS_UNAVAILABLE`, so the person can ask again at once instead of waiting out the cooldown. The cause is logged.
  - The message: "482913 is your BOTA code. It expires in 5 minutes. Never share it."
- **Seen with AfroMessage (2026-12-11):** the key works (`/api/balance` answers). A beta account sends only to contacts verified in its dashboard ("You need to verify your contacts while beta testing the system"); refusals come back as HTTP 200 with `acknowledge: "error"` and `response.errors`, which we now log with numbers hidden.
- **To confirm:** GeezSMS's exact answer to a send (the docs show only the webhook).

## Skipped on purpose (for now)

| Thing | Who uses it | Why not yet |
|---|---|---|
| Microservices | Uber, Netflix | Shopify chose against them at far bigger size (decision 1) |
| Kafka / event streaming | Uber, Airbnb | We have one database. Notifications are written in the same transaction |
| Kubernetes, many regions | Everyone large | One server plus managed PostgreSQL covers Ethiopia's launch |

## How every new piece uses this file

1. Before planning, find the reference for each major decision and check that it exists.
2. The plan gets a **References** section that maps each decision to its sources.
3. Add the decision here with its status (✅ done, 🟡 partly done, ⏭ next, 🗓 planned, ⚠️ open question).
