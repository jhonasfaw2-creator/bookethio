# Changelog

What was built and tested, by date. Newest first. Decision numbers refer to [ENGINEERING-PRINCIPLES.md](ENGINEERING-PRINCIPLES.md).

## 2026-12-14

**Settings in Airbnb's colours, and the sign-in code fills itself.**
- **Settings, You and Business tab:** plain ink icons and chevrons (no violet tiles), bold ink section headings, ink switches, an ink avatar. Violet stays for the main buttons and the "needs doing" dots, the way Airbnb keeps its brand colour for actions. The font stays Inter: Airbnb Cereal is licensed to Airbnb only.
- **Code autofill on Android:** when the sign-in text arrives, Android asks "Allow BOTA to read this message?" and one tap fills and checks the code (Google's SMS User Consent API through `smart_auth`; no SMS permission, no change to the message). iPhone keeps the keyboard's one-time-code suggestion.
- **AfroMessage beta:** codes reach only numbers verified in the AfroMessage dashboard until the account leaves beta; other numbers are refused ("unverified contact number").

**Branded launch screen.** The system launch screen (Android, including the Android 12+ splash, and iOS) now shows the Ribbon B on violet instead of plain violet, at the size and spot where the app's own splash draws it (112 points, 30 above centre). The splash and the welcome film now start with the B already whole and go on from there (the "Bota" word, the lift), so opening the app reads as one motion. Apple asks for a launch screen "nearly identical to the first screen of your app" (Human Interface Guidelines, Launching).

**Business owners find the sign-up.** The welcome screen has "I have a business" under Explore BOTA (sign in, then the business sign-up). Home shows a "Have a business? List it free" card to guests and customers, after the Popular rail, closed with its × and remembered; people who already have a business don't see it. Same idea as Booking.com's "List your property" and Airbnb's "Airbnb your home", which stay in view instead of inside a menu.

**Business tab tidied, services made clear, photos required at sign-up.**
- **Business tab:** Services, Hours, Photos and Share stay in view; the rest sits in three groups that open with a tap: *Money and booking rules* (deposit, payout, instant booking, home visits), *Customers and growth* (reviews, customers, insights, loyalty, offers, come-back reminders, gifts) and *Page and location* (details, map pin). A group with something to do (no payout, no map pin) shows a violet dot and starts open.
- **Services:** the page lists regular and premium services apart, with "Add a service" and "Add a premium service". The service sheet starts with a Regular or Premium choice; premium asks for what's included and explains that a regular and a premium version are two services ("Haircut" next to "Premium haircut").
- **Sign-up:** a business now needs both a cover photo and a profile photo (logo or owner) to continue; the four extra photos stay optional.

**Book from the QR code, no app needed.** Scanning a business's QR code (or opening its link) now shows "Two ways to book": **Book now, here** or **Get the BOTA app** (and "Open it" for people who have it). Booking on the web page: choose a service, a day and a free time, type your phone number and the SMS code (and your name the first time), then pay the deposit on Chapa's page. The page after paying shows the code to show at the business. The same account works in the app later, where people cancel, move, review and send gifts. Built on the existing API (one plain script at `/b/book.js`, allowed by the site's security policy); tried end to end in a phone-sized browser with test payments.

**Groups, home visits and gifts (to stand out at launch).**
- **Group bookings:** pick 1 to 10 people in the time sheet. One booking holds side-by-side seats for the same time (the overlap rule now covers a range of seats), so a bridal party gets chairs together; times show only when enough seats are free together. The price and deposit cover everyone. A group booking can't be moved; it is cancelled and booked again. It follows the business's normal rules (a deposit confirms it).
- **Home visits:** a business marks a service "Also at the customer's place" and sets one home visit fee. The customer picks "At my place", types the address or uses their location; the fee is added once. The business sees "home visit" on the booking with the address and a Directions button. Search has a "Comes to you" filter.
- **Gifts:** "Send a gift" on the page of a business that has a payout account: an amount (ETB 200 to 2,000 in the app), the person's name and phone, a message, then pay through Chapa. Chapa sends the business its share directly, so BOTA never holds gift money. The person gets an SMS with an 8-character code (and a notice if they have the app); it lasts 12 months and can be spent in parts. The business types the code in Business › Redeem a gift and takes an amount off the bill. You › Gifts lists gifts sent and received.

**Live line and growth.**
- **Live line:** a business turns on its line from Today. Customers see "Live line · 2 waiting · about 1 h" on its page, join for a service, follow their place ("You're 3rd in line · about 40 min") and leave it; refreshed every 20 seconds. The business calls the next person (who is told "It's your turn"), seats them (a real booking in a free seat, so online bookings can't take it) or skips them (who is told). Up to 30 in a line; the wait is the service time of everyone ahead shared across the seats.
- **Loyalty card:** every 3, 5, 8 or 10 visits earns a reward the business names. Customers see their progress as dots on the business page and are told when the card is full; the business sees "Card full" on the customer page and taps Give reward, and the card starts again.
- **Offers:** up to three deals with an end date, shown on the business page and in an Offers rail on Home. Honoured at the business.
- **Come-back reminders:** after 2 to 12 weeks without a visit (and nothing booked since), one "Time for another visit?" notice per visit; in-app and push, so no SMS cost.

**Walk-ins and customers (first of the owner's five new areas).**
- **Walk-ins:** Today has a Walk-in button: service, now or later today, optional name and phone. The walk-in takes a free seat (the same seat rule as online bookings), so nobody books that time online; a full house is refused. Walk-ins show "walk-in" and stay out of the owner's own bookings; only a walk-in who gave a number gets reminders.
- **Customers:** Business › Customers lists everyone who booked or walked in with a number, one entry per phone, with visits, spend, no-shows, last and next visit, the full history, a Call button and a private note.

## 2026-12-13

**Store listing and server checks.**
- **Store listing** in `docs/store/LISTING.md`: name, short description, subtitle, keywords, full description and release notes for both stores (each checked against its length limit), categories, content rating answers, Google Play data safety, App Store privacy labels, and notes for the reviewers. Store images in `docs/store/art/` (Play icon 512, App Store icon 1024, Play feature graphic 1024 × 500); `docs/store/capture.sh` and `make_store_screens.py` take and frame the screenshots (1080 × 1920 for Play, 1320 × 2868 for the App Store, phone bars cropped).
- **Report a review** (App Store Guideline 1.2): anyone signed in can report a review with a reason; three reports hide it and take it out of the rating; the team hides or keeps it in Admin › Reports › Reported reviews.
- **Sign-in for the store reviewers:** `STORE_REVIEW_PHONE` and `STORE_REVIEW_CODE` give one number a fixed code and no SMS, because the reviewers can't receive Ethiopian SMS.
- **Server checks against the real data:** every public page for all 10 businesses and every signed-in page for all 17 accounts answered without errors; production packages have no known vulnerabilities (5 moderate advisories are in development-only tools).
- **Rate limits fixed for launch:** behind the HTTPS proxy every user would have shared one limit of 100 requests a minute. `TRUST_PROXY` now reads each visitor's real address; signed-in requests count per account (120 a minute, verified token), others per address (600 a minute, room for shared mobile addresses).

**Directions to the exact spot.** Every Directions button (business page, booking, You're booked, card menu) now opens Google Maps navigation to the business's pinned spot (Maps URLs `dir/?api=1&destination=lat,lng`), and falls back to the name and address only when a business hasn't pinned. Owners set the pin two ways: "I'm at my business now" (phone GPS) or "Paste a Google Maps link" (Share › Copy link in Google Maps). The server reads the spot from the link (`lib/maps-link.ts`: the place pin `!3d…!4d…`, `?q=`, the map centre, or plain "lat, lng") and follows short `maps.app.goo.gl` links one redirect at a time, only on Google's map hosts.

**Pre-launch pass (owner's list, steps 1 to 8).**
- **Push:** the app now registers with the standard Firebase token (the newer installation-ID mode failed on the A06 and blocked the token); the server sends to either kind of address. On the A06 the phone still couldn't reach Firebase Installations ("service unavailable"), which points to the phone's network (Private DNS, VPN or data saver); to check on the phone.
- **Search** redrawn from the approved Home prototype: recent searches, quick filters (Near me, Free today, Top rated, Under ETB 500), a Browse grid of glass icons and compact result rows. Every business page and admin page now has the BOTA header (round back button, bold title).
- **Add to calendar** on the booking page and on "You're booked" (the phone's own calendar opens, filled in), and **Call** the business from the booking. Bookings now carry the business phone and address.
- **Notifications list** redrawn: grouped by Today, Yesterday and Earlier, unread dot, mark read at once, settings gear.
- **Deposit and payout page** made minimal: three choice pills, one field, a one-line example; free cancellation and "Where your money goes" as rows; the payout account opens in its own sheet.
- **Name and legal:** "BookEthio" removed from everything people see. Privacy policy and terms rewritten for deposits through Chapa, payout accounts, push, photos and add to calendar. The code screen now says codes last 5 minutes, as the server does (it said 2).
- **Cancel reasons:** customers and businesses pick an optional reason; it is stored, sent to the other side and shown with who cancelled.
- **Locations:** businesses pin their spot from the phone (sign-up and Business tab); Search has Near me, which explains first, then asks for location, sorts nearest first and shows "1.2 km". Uses geolocator 14.1.2; no map yet (Google Maps needs a key from the owner).
- **Motion:** pulling Home writes the Ribbon B as one pen line; holding a business card offers Book, Save, Share and Directions.

**Fixes from the owner's first full run on the A06.**
- **One service sheet** for sign-up and the Business tab (add and edit): name and price, how long it takes as pills, and a Premium switch with "What's included" items as chips. It scrolls inside the space the keyboard leaves and Save stays above the keyboard, so nothing typed is hidden. Premium can now be turned on or changed after sign-up, and a service can be deleted from the same sheet.
- **Payout:** choose a mobile wallet (telebirr) or a bank account first; banks open a searchable list. Same picker at sign-up and in Business › Payout. When Chapa refuses an account the app now says why ("Chapa says this isn't a valid Hijra Bank account number"). Chapa's test key only offers its test banks; telebirr and CBE appear with the live key.
- **Insights** sheet redrawn and made scrollable (it overflowed on the A06).
- The go-live loader is centred.

**You tab and settings (UI redesign).** Built in the settings style of the approved Business tab.
- **You tab:** a big title; the photo (camera badge), name and number with Edit; a "List your business" or "Switch to your business" card (Airbnb keeps "Switch to hosting" on its profile tab); saved businesses as the Home cards, with un-save and Undo; then rows for your bookings, notifications, language, area, Reduce effects, help, privacy, terms, sign out and delete account. A guest sees a violet sign-in card instead of the name, and only what works without an account.
- **Reduce effects:** a switch that turns every glass bar into a plain frosted bar, saved on the phone (planned in FOUNDATIONS for budget phones).
- **Notifications page:** one real switch (booking updates in BOTA and as phone alerts), plus text reminders shown as always on, because the server sends them for every booking.
- **Help page:** questions that open in place, answers rewritten to match the server (deposit refunds, moving once, no-show disputes within 24 hours, 60 days ahead, 3 bookings per business), and the contact and legal rows.
- **Edit name** is a sheet with the sign-in name field; language and area are choice sheets with ink ticks.
- The Business tab now uses the same shared rows (`widgets/settings_parts.dart`).

**First launch and sign-in (UI redesign).** Follows the approved first-launch film (2026-12-11).
- **Launch screen:** plain BOTA violet on Android (including Android 12+, where the system icon is hidden) and iOS, so the hand-over to the app can't be seen.
- **Welcome film**, first launch only and signed out: the Ribbon B writes itself, "Bota" rises, the loop unrolls into a ribbon that pulls the screen from violet to white, and one continuous shot goes from finding a place to picking Friday 10:30, paying the deposit and "Confirmed". It loops from the unfurl. "Explore BOTA" opens the app as a guest; "Sign in" opens sign-in on top of it. Built in Flutter code with one clock and the prototype's timings, curves and springs; haptics on the first pass only; Reduce motion turns every move into a 150 ms fade with no ribbon. The prototype's teal "Paid" and "Confirmed" became violet (three-colour rule).
- **Returning users:** the mark writes itself and the violet lifts away over the home screen that loaded underneath, in under 2 seconds.
- **Sign-in screens redrawn:** a round back button, one big title, the phone number in the grouped outline with "+251" fixed and digits shown in threes (a pasted 0 or 251 is dropped), and the violet pill. The code is one field shown as six boxes, so pasting and SMS autofill work; a wrong code shakes, turns red and clears. "Wrong number? Change it", a countdown to "Send a new one", and the pen loader while checking. The name screen uses the same field.
- The Sora font (SIL OFL) is bundled for the wordmark.
- 10 new tests; 220 app tests pass.

**Server additions (step 6), part 2: next free time.**
- Every business in `GET /providers` and on its page now has `nextFreeAt`: the first time in the next 7 days a customer could book its shortest service. The server works it out with the same rules as the booking calendar: opening hours, the break, days off, an hour's notice, bookings already made and how many chairs there are. It is null when the business is full all week, closed or not taking bookings.
- One list request loads hours, days off and bookings for every business on the page in three queries.
- The app shows it on business cards: "Today 2:30 PM", "Tomorrow 9:00 AM" or "Thu 9:00 AM" on the photo next to a clock, and "Next free …" in the wide card's details. The short form keeps the label clear of the heart button.
- Distance (map pin and kilometres) is left until after launch.
- 7 new server tests (556 pass); 7 new app tests (210 pass).

**Server additions (step 6), part 1.**
- **"Other" kind of business:** a new `other` category. A business that picks it gives its own name ("Tailor"), which customers see in place of the category's name in lists and on its page. Sign-up has an "Other" tile that asks "What do you do?".
- **Premium services:** a service can be premium with up to 10 things it includes. The business page shows each one on its own dark card above the other services, with "Book premium". Sign-up's service sheet has a Premium switch and "What's included".
- **Earnings from the server:** `GET /providers/me/earnings?range=week|month` sums the business's share (the deposit less BOTA's fee) of every deposit paid, by the Addis day it was paid. Deposits given back are left out; ones kept after a late cancel or a no-show count. The Earnings tab now reads it instead of working it out in the app.
- Migrations `0020_other_premium` and `0021_seed_other_category`.
- 8 new server tests (549 pass); app tests updated (203 pass).

**Provider sign-up (UI redesign, step 5 of 5, part 3).** Follows the approved provider sign-up v2.
- Three parts, each opening with an intro ("Step 1: Tell us about your business"), a three-segment progress bar, and Back and Next at the bottom.
- **Part 1:** kind of business as glass-icon tiles; name, the phone from sign-in, area chips or "Another area", and an optional street or landmark; a switch per day, one opening and closing time, an optional lunch break, and how many customers at the same time.
- **Part 2:** services from a sheet (name, price, length chips); the deposit as part of the price (10 to 100%) or a fixed amount, with a live example in birr, the free-cancel window (12, 24 or 48 hours) and the rules in one grey box.
- **Part 3:** payout to telebirr or a bank, optional with "Skip for now"; the cover with the profile photo over its corner and up to 4 more (only the cover is required); a review with Edit on each part.
- **Go live:** the pen-line B while the business, deposit, capacity, payout and photos are saved, then "You're on BOTA" with a payout reminder if it was skipped. A later save that fails is named there instead of failing the sign-up.
- Not built yet, waiting on the server: the "Other" kind with its own name, and premium services.
- 5 new tests; 202 app tests pass.

**Provider side: Business tab (UI redesign, step 5 of 5, part 2).** Follows the approved provider home prototype.
- A page card with the cover (or the category's glass icon), the profile photo on its edge, name, category and area, Verified or "Waiting for review", and View page, which opens the page as customers see it.
- One list of settings rows, each with its current value: Services (on offer and paused), Hours, Deposit, Payout ("Not set yet" in violet until an account is added), Photos, Share your page, and Instant booking.
- "More": Reviews, Insights, Details and location, and Help.
- "Switch to booking" as a full-width outlined button, then Sign out and Delete account.
- Services moved to their own page with a switch per service. Pausing new bookings now lives only on Today.
- 3 new tests; 197 app tests pass.

**Provider side: Today and Earnings (UI redesign, step 5 of 5, part 1).** Follows the approved provider home prototype.
- **Two sides in one app:** the You tab's "Switch to your business" and the Business tab's "Switch to booking" write the pen-line B, then open the other side. The app opens on the side used last.
- **Tabs:** Today, Earnings and Business under the glass tab bar, in place of Dashboard, Calendar, Bookings and Business. The week view and the full bookings list open from links on Today.
- **Today:**
  - a "Taking bookings" pill that pauses new bookings after a confirm sheet;
  - a summary line, then requests with Accept and Decline;
  - a late customer with "Did they come?": No-show opens 15 minutes after the start, and the sheet says the business keeps its share of the deposit and the customer can dispute for 24 hours;
  - "Next up" with Call and Check in, which opens 15 minutes before the start and checks the last 4 characters of the booking code, or goes ahead without them;
  - "With you now" with Mark done, the rest of the day under a moving now line, and "Earlier".
- **Earnings:** the share of deposits after BOTA's 10% for this week or this month as violet bars, where Chapa sends it (or that it is waiting, with Add), and recent deposits. It is worked out from the bookings for now; cancelled bookings are left out.
- The old dashboard screen is removed.
- 9 new tests; 194 app tests pass.

**Bookings tab (UI redesign, step 4 of 5).** Follows the approved Bookings prototype.
- **Upcoming:**
  - a time waiting for payment sits on top on a violet tint, with a ring that empties over the 15-minute hold and Pay;
  - the next visit is a large card: the day, the time, the service, the place and Directions;
  - the rest are listed under "Later" with "in 6 days".
- **Past:**
  - completed visits have five stars in the row; tapping one fills the stars and opens the review with that many;
  - a no-show says "Deposit kept · I was there", then "Under review" after a dispute;
  - cancelled, declined and unanswered bookings say what happened to the deposit.
- **Booking page:** status, the date and time, the code to show, a bar of the free-cancel time left with the exact end, payment, and the place with Directions. "Move to another time" opens the same Choose a time sheet as booking; after a move the new time rolls in and "Moved" appears. When moving is not allowed, a line says why.
- **Cancel:** a sheet that says what happens to the deposit before anything is sent ("comes back through Chapa, less Chapa's small fee", or "goes to the business. You won't pay the rest.").
- **Empty state:** the calendar glass icon, one line, and "Find a place", which opens Search.
- An Upcoming / Past switch whose pill springs across while the lists slide; the large title hands over to a glass bar. Reduce motion turns each move into a short fade.
- The old booking screen is removed; moving a booking now uses the time sheet.
- 6 new tests; 192 app tests pass.

## 2026-12-12

**Booking flow (UI redesign, step 3 of 5).** Follows the approved booking prototype.
- **Business page:**
  - swipeable photos with a "1 / 5" counter under glass Back, Share and Save;
  - a white sheet over the photos with the profile photo on its edge;
  - name, rating, area, distance and today's hours;
  - Call, Directions, Share and Save tiles;
  - services with a "+" that turns into a check;
  - free times today, the deposit and cancelling rule in plain words, and reviews;
  - a floating glass bar with "From ETB …" and Book.
- **Choose a time:** a sheet over the business page with:
  - service chips;
  - a 14-day strip, with closed days struck through;
  - times grouped Morning, Afternoon and Evening;
  - "Next free" on full days;
  - a glass bar whose summary rolls to the new choice.

  Choices are ink; violet is kept for Continue.
- **Review and pay:**
  - the booking card with Change;
  - the price split (deposit now, the rest at the business) and the cancelling rule;
  - a glass "Pay ETB …" bar.
- **Paying:**
  - a ring that empties as the 15-minute hold runs out;
  - ink radio choices for Chapa and test payment, plus telebirr marked "Coming soon";
  - the secure-page note;
  - the Ribbon B pen-line loader while BOTA waits for Chapa.
- **You're booked:** the violet circle springs in, two rings spread, and the check draws; then the ticket with the code to show at the business, plus Directions, Share and Bookings.
- Sign-in is still asked for only after a time is chosen.
- App: 186 tests.

**Home header: tried an Airbnb-style top, went back to the soft glow (B).**
- The Airbnb-style top (search pill and category strip) was built and tried on the phone; the owner chose B instead, so Home is back to the white page with a soft violet glow.
- Then, at the owner's request: the Ribbon B is gone; the top is a soft lavender panel with large rounded bottom corners, ending halfway down the search, with three faint rings in the corner. Category icons are smaller (50 instead of 64) with tighter rows.
- Kept from the try: wide cards show the review count and a "Loved by customers" tag (4.8+ stars, 10+ reviews).
- App: 183 tests.

**New Home (UI redesign, step 2 of 5).**
- Home now follows the locked v5 prototype:
  - a violet band with the location pill, bell, avatar and "Selam, Hana. What can we book?";
  - the search field on the band's edge, which docks on a white glass strip as you scroll;
  - Book again and Your next booking, from the person's own bookings;
  - the glass category grid (seven kinds plus More);
  - the Popular rail and the Top rated cards;
  - a business with no photo shows a soft tint of its category colour and its glass icon.
- The bottom bar is now the floating glass tab bar: Home, Bookings and You, with the selected tab in a brighter lens and showing its label, plus a round search button.
- Saving a business pops the heart, and a toast offers Undo.
- Glass shadows are drawn only outside the shape, so no grey shows through the glass.
- Not yet built from the prototype:
  - the tab bar shrinking on scroll;
  - the long-press card menu;
  - the photo growing into the business page;
  - the Ribbon B pull-to-refresh.
- "Next free" and distance appear only once the server sends them; it doesn't yet.
- App: 183 tests.

**Design basics in the app (UI redesign, step 1 of 5).**
- The app's shared colours, type and theme now follow the approved prototypes: BOTA violet `#914DE6`, ink `#222222` and white only. Red is kept for errors and destructive actions. The names stay the same, so the screens built before the redesign pick up the new look without being rewritten.
- Inter is now bundled (four weights, SIL OFL 1.1). Before this the app fell back to Roboto.
- Buttons are 52 px pills. Fields have a 14 px radius and a 2 px ink focus ring. Selected chips turn ink. Bottom sheets have a 28 px radius.
- New building blocks in `app/lib/design_system/widgets/`:
  - `BotaButton`, with a spring press, a light sweep when it becomes ready, loading dots and a grey disabled state;
  - `GroupedFields`, the Airbnb-style stacked fields;
  - `GlassSurface`, with a no-blur "lite" mode for budget phones;
  - `BotaGlassIcon`, the twelve category glass icons.
- Phosphor fill icons (MIT) are bundled directly, because `phosphor_flutter` 2.1.0 does not compile on Flutter 3.50.
- Reduce motion turns off the press scale and the sweep.
- Design kit to try on a phone: `flutter run -t lib/design_kit_main.dart`.
- App: 180 tests.

## 2026-12-11

**Real SMS (Phase 3, decision 30).**
- Login codes and reminders can go through AfroMessage or GeezSMS. `SMS_PROVIDER` picks the company and its token goes in `backend/.env`.
- If the SMS company refuses a code, the code is deleted and the app asks the person to try again. The company's reason is logged with the phone number masked.
- Tried live with AfroMessage and the code arrived on a real phone. A beta AfroMessage account sends only to numbers verified in its dashboard.
- Backend: 540 tests.

**Share links and QR codes (Phase 3, decision 29).**
- Every business has a booking link, `<address>/b/<slug>`. The business tab shows it with a QR code, a copy button and a share button.
- In a browser the link opens a web page with the services, prices and deposits, plus preview tags for Telegram and WhatsApp. Its button opens the app on that business (`bota://b/<slug>`).
- Android App Links are ready. They switch on once BOTA has a domain and a release signing key (`ANDROID_CERT_SHA256`).
- Tried live through a Cloudflare tunnel and on a phone.
- Backend: 526 tests. App: 167 tests.

**Amharic postponed.** The app stays English for launch; the language switch remains for later.

**Payments admin and no-show disputes (Phase 2, decision 28).**
- A paid no-show is recorded with its time and the customer is told. The customer can dispute it once, within 24 hours.
- New admin Payments screen with three tabs:
  - *Needs attention:* open disputes (refund the customer or keep the no-show) and failed refunds (retry, or mark settled by hand).
  - *Owed:* deposits BOTA holds for businesses without a payout account. A recorded payout can't be more than what is owed.
  - *All payments:* every payment, with fees, the split and any refund.
- Every admin action goes into the audit log.
- Fixed: admin screens crashed in debug builds on reload or search.
- Tried live in Chapa test mode:
  - The refund path returned ETB 102.50 (deposit plus fee).
  - The reject path kept the deposit.
  - A second dispute on the same booking was refused.
- Backend: 519 tests. App: 164 tests.

**Payments in the app (Phase 2).**
- Customers see each service's deposit. "Book and pay" holds the time for 15 minutes and opens the pay screen.
- The booking confirms by itself when the customer returns from Chapa.
- Booking cards show:
  - whether the deposit is still to be paid,
  - the deposit once paid,
  - how a refund is going.
- The cancel dialog says whether the deposit comes back.
- Businesses set their deposit (percent, fixed amount or full price), the free-cancel window and the bank or telebirr account they are paid into.
- Every rule was tried live in Chapa test mode:
  - pay;
  - unpaid hold released after 15 minutes;
  - one free move, with a second move refused;
  - early cancel refunded;
  - business cancel refunded with the fee;
  - late cancel and late move refused or kept;
  - no-show allowed only 15 minutes after the start.
- App: 157 tests.

**First real Chapa payment (test mode).**
- Chapa adds its fee on top for the customer: a deposit of ETB 50 means ETB 51.25 paid. The server accepts this.
- When the customer is not at fault, the refund includes that fee, and BOTA bears it.
- Backend: 506 tests.

**Chapa API v2 (Phase 2, decision 27).**
- Each deposit is split at Chapa: 90% to the business's subaccount, 10% to BOTA.
- Webhooks are signature-checked, and every payment is verified with Chapa's API before it counts.
- Refunds still in progress at Chapa are followed until done.
- Backend: 502 tests.

**Deposits (Phase 2, decisions 24–26).**
- A deposit is at least 10% and at least ETB 50.
- The time is held for 15 minutes while the customer pays.
- Cancel before the free-cancel window: refund minus the gateway fee, or one free move.
- Late cancel or no-show: the business keeps the deposit.
- Business cancels: full refund.
- Late or double payments are refunded.
- Refunds go out through a queue that retries.
- Backend: 460 tests.

**Push notifications.**
- Android registers its Firebase Installation ID after sign-in.
- A push that arrives while the app is open refreshes the bookings.
- Tested on a real phone: a booking accepted on the web reached the phone in about 5 seconds.

**Phase 1 finished.** Push live once the server key is set.

## 2026-12-10

**Phase 1 (decisions 21–23).**
- **Reminders** go out 24 hours and 2 hours before a booking, in the app and by SMS. Each is sent at most once, even across restarts.
- **Cancellation policy** on every business page.
- **Browsing without an account.** Sign-in is asked for only when booking, and the person returns to where they were.
- **Push notifications, server side.** Uses an outbox through Firebase Cloud Messaging.
- **Chair count.** A business can serve several customers at once. Double booking is still refused, per chair.
- Backend: 415 tests. App: 124 tests.

**Decisions.**
- Name: BOTA for now. The store app ID waits until the name is final.
- Chair count moves into Phase 1.
- Spec review: [BOTA-REVIEW.md](BOTA-REVIEW.md).

**End-to-end check in a browser** (customer and provider side by side). Fixed what it found:
- The provider dashboard was a stub showing 0. It now shows real numbers.
- Provider booking tabs grouped bookings wrongly. Only allowed actions are offered now.
- Placeholder names on Home were replaced with real data.
- Browsers were blocked from sending PATCH and DELETE (CORS).

## 2026-12-09

**Phase 0** (PR #15):
- Unanswered requests expire after 24 hours.
- "Declined" is its own status.
- A timer runs background jobs.
- Ratings are sorted fairly.
- Opening hours are set in one place.

**Full check of every screen.**
- Demo text and made-up data removed:
  - the fake calendar,
  - the fixed badge count,
  - "Demo code: 123456",
  - the `mock://photo.jpg` profile photo.
- Account deletion added: in the app, plus a web page at `/legal/delete-account`, as Apple and Google require (decision 13).
- Privacy policy, terms of service and help pages written.
- Found: Ethiopia's data protection law may require hosting in Ethiopia (decision 12).

**Reviews and photos (decisions 14–15).**
- **Reviews:**
  - Rate a completed visit within 30 days, one review per booking.
  - The business can reply once, in public.
- **Photos:**
  - Profile photo, business cover and a gallery of up to 8.
  - Every photo is re-encoded, with GPS and device data removed.
  - Fixed a hole that let someone claim another person's photo.

**App connected to the new backend.**
- Returning users go straight home.
- An expired login renews itself quietly.
- A dropped connection never signs anyone out.
- Real booking references (`BE-7KQ2MX`) show on every side.

**First two-phone test** (a provider on a Galaxy S20, a customer on a Galaxy M13). Fixes:
- city-wide browsing;
- real opening times;
- Edit Profile works;
- sign-out works;
- one account can be both a customer and a business.

**Backend piece 5: admin.**
- Users, businesses, categories, bookings and reports.
- Suspending a user signs them out everywhere.
- Every admin action goes into an append-only audit log.
- Backend: 306 tests.

**Safe retries for bookings.** An `Idempotency-Key` header, Stripe-style, so a double tap or a retry never books twice.

**Backend piece 4: slots, bookings, notifications.**
- Free slots every 30 minutes in Addis Ababa time.
- The database refuses double bookings.
- Booking for someone else.
- At most 3 upcoming bookings per customer at one business.
- Backend: 258 tests.

## 2026-12-08

**Backend piece 3: categories and providers.**
- 8 categories.
- One-step business onboarding; a business is live right away.
- Services with prices in birr; weekly hours and days off.
- Search, filter and sort.
- Demo data for testers and app reviewers.
- Backend: 194 tests.

**First run on a real phone** (Samsung Galaxy S20, Android 13): login, onboarding and a published business.

**Backend piece 2: login.**
- Phone number plus a 6-digit code.
- Rate limits.
- Refresh tokens with reuse detection.
- Roles assigned by the server.
- Backend: 108 tests.

**Backend piece 1: foundation.**
- Strict TypeScript.
- Commit hooks: format, Conventional Commits, secret scan.
- Settings checked at startup.
- One error format for the whole API.
- Logs that hide tokens, codes and phone numbers.
- PostgreSQL 18 with migrations.
- Docker.
- CI and CodeQL.

**Backend design approved.**
- Stack: TypeScript, Fastify, Zod, Drizzle and PostgreSQL ([ADR 0001](adr/0001-backend-stack.md)).
- Login by phone number and one-time code.
- Times in Addis Ababa time.
- Money in santim.

**App recovered.**
- All 75 Dart files were recovered from the debug build on a phone, after the original folder was lost in a PC format.
- Backed up to a private GitHub repository.
