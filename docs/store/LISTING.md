# Store listing: BOTA

Everything the Google Play Console and App Store Connect ask for, ready to paste. Character counts were checked by a script against each store's limit. Last updated 2026-12-13.

**Still needed from the owner before submitting:** the final app ID (Google Play refuses `com.example…`), a support email, the privacy policy at a public address (needs hosting), the Play account type, and two settings on the live server: `STORE_REVIEW_PHONE` and `STORE_REVIEW_CODE` (see "Notes for the reviewers").

## Text

### App name (both stores) (23 of 30 characters)

```
BOTA: Book Appointments
```

### Google Play short description (75 of 80 characters)

```
Book barbers, salons, spas and clinics in Addis Ababa. Pay a small deposit.
```

### App Store subtitle (26 of 30 characters)

```
Book appointments in Addis
```

### App Store promotional text (129 of 170 characters)

```
Find a place, pick a free time and hold it with a small deposit. Your booking is confirmed at once, with reminders before you go.
```

### App Store keywords (91 of 100 characters)

```
booking,appointment,barber,salon,spa,clinic,dentist,gym,Addis Ababa,Ethiopia,beauty,haircut
```

### Release notes / What's New (190 of 500 characters)

```
First release of BOTA: find places in Addis Ababa, book a free time, pay a small deposit through Chapa, and manage your bookings. Businesses can list for free and take bookings the same day.
```

### Full description (1476 of 4000 characters, the same on both stores)

```
Book your next haircut, nails, massage, clinic visit or car wash in Addis Ababa, without calling around.

FIND A PLACE
Search by service or area, or browse by kind of business: barbers, beauty, spas, clinics, dentists, gyms, car care, photographers, tutors and more. Each place shows its services and prices, photos, reviews and the next free time.

PICK A TIME THAT WORKS
See the real free times for the day you want and book in a few taps. Your phone number is all you need to sign in: no password.

HOLD IT WITH A SMALL DEPOSIT
Some places ask for a small deposit, paid safely through Chapa. Your booking is confirmed straight away, and you pay the rest at the business. Before you pay, you see exactly until when you can cancel for free.

STAY ON TOP OF YOUR BOOKINGS
Get a text reminder a day before and two hours before. Move or cancel a booking from the app, add it to your calendar, call the business, or get directions to its door. Rate your visit afterwards.

NEAR YOU
Turn on Near me to see the closest places first, with how far each one is.

FOR BUSINESSES
List your business for free with the same account and start taking bookings the same day. Set your services, hours and deposit, see today's bookings at a glance, and get your share of each deposit paid to your bank or wallet. Share your own booking link and QR code with customers.

BOTA keeps 10% of each deposit as its fee. Booking without a deposit costs nothing.

Questions? Open You > Help in the app.
```

## Categories

- **Google Play:** category *Lifestyle*; tags: Appointments, Beauty, Health & Fitness services.
- **App Store:** primary *Lifestyle*, secondary *Business*.
- **Contact:** the support email (once set up); website: the BOTA domain once hosted.
- **Privacy policy URL:** `https://<domain>/legal/privacy` (the server already serves it from `backend/legal/privacy.md`).
- **Account deletion URL (Google Play):** `https://<domain>/legal/delete-account`.

## Images

| File | What it is | Rule |
|---|---|---|
| `art/play-icon-512.png` | Google Play icon, 512 × 512, 32-bit PNG | Play rounds the corners itself |
| `art/appstore-icon-1024.png` | App Store icon, 1024 × 1024, no transparency | Apple HIG, App icons |
| `art/play-feature-graphic.png` | Google Play feature graphic, 1024 × 500 | No transparency; text away from the edges |
| `screens/play/*.png` | Phone screenshots, 1080 × 1920 | 2 to 8; long side at most twice the short side |
| `screens/appstore/*.png` | iPhone 6.9-inch screenshots, 1320 × 2868 | Up to 10 |

Images are made by `docs/design/tools/make_store_art.py` and `make_store_screens.py`.

**Screenshots, in order** (captions are on violet above each screen):

1. Home: "Book any appointment in Addis Ababa"
2. A business page: "See prices, photos and reviews"
3. Choose a time: "Pick a free time that suits you"
4. Review and pay: "Hold it with a small deposit"
5. Bookings: "All your bookings in one place"
6. Business, Today: "Run your business from your phone"

How to make them: seed the demo businesses (`cd backend && pnpm db:seed-demo`), open the app on the phone, run `bash docs/store/capture.sh` and follow it screen by screen, then `python3 docs/design/tools/make_store_screens.py`. The Android status and navigation bars are cropped off, because Apple rejects screenshots showing another platform (App Review Guideline 2.3.3).

## Content rating (Google Play IARC questionnaire, Apple age rating)

- Violence, sexual content, bad language, drugs, gambling, horror: **none**.
- Users can interact: **yes, limited**. Customers write reviews of businesses they visited; there is no chat. Anyone signed in can report a review; three reports hide it until the team decides (Admin › Reports › Reported reviews).
- Shares the user's location with others: **no**. Businesses choose to show their own address and map pin.
- Digital purchases: **none**. Deposits pay for services used in person.
- Expected result: **Everyone** (Google Play) and **4+** (App Store).

## Google Play: Data safety

From `backend/legal/privacy.md`. All data is sent over HTTPS. People can delete their account in the app (You › Delete account) or from the web page above.

| Data type | Collected | Shared | Why | Optional |
|---|---|---|---|---|
| Name | Yes | No | Account, app functionality | No |
| Phone number | Yes | No | Account (sign-in code), app functionality | No |
| Photos | Yes | No | Profile photo, business photos | Yes |
| Precise and approximate location | Yes | No | Near me sorting; a business's own pin | Yes |
| Purchase history | Yes | No | Deposits, refunds, disputes | No |
| Other financial info | Yes | No | Business payout account | Yes (businesses only) |
| Other user-generated content | Yes | No | Reviews, booking notes | Yes |
| Device or other IDs | Yes | No | Push notification address | Yes |

Payment details (card numbers, wallet PINs) are entered on Chapa's page and never reach BOTA. Chapa, the SMS company and Firebase Cloud Messaging process data for us as service providers, which Google Play does not count as sharing.

## App Store: App Privacy

- **Data linked to the user:** Contact info (name, phone number), User content (photos, reviews), Purchases (deposit history), Financial info (businesses' payout account), Identifiers (push address), Location (a business's own pin).
- **Data not linked to the user:** Location for Near me (used to sort the list; not stored).
- **Tracking:** none. No advertising, no data brokers, no third-party analytics.

## Notes for the reviewers

Paste into App Store Connect › App Review Information, and Google Play › App access.

```
Sign-in uses a one-time code sent by SMS to an Ethiopian number. Please use:
Phone: <STORE_REVIEW_PHONE without +251, e.g. 900000777>
Code: <STORE_REVIEW_CODE>
(No SMS is sent to this number; the code above always works.)

Deposits pay for services that people receive in person at the business
(haircuts, clinic visits, car washes), so they go through Chapa, a licensed
Ethiopian payment company, not in-app purchase (App Review Guideline
3.1.3(e), goods and services used outside the app).

To see the business side, open You > List your business.
Reviews can be reported from any review (Report), and the team hides or
keeps them in the admin area (Guideline 1.2).
Account deletion: You > Delete account.
```
