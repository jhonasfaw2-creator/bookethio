# BookEthio: recovery notes and roadmap

App recovered from the phone's debug APK into `bookethio_app/` (all 75 Dart files, original code with comments).
`flutter analyze`: 0 errors, 0 warnings, 63 deprecation notes (`material.dart` → `material_ui`).
The app hasn't been run yet (no Android SDK, no backend), so on-screen bugs are still unknown.

## What works and talks to the backend
| Area | Features |
|---|---|
| Login | Phone → OTP → choose account type → profile setup, saved session, logout |
| Customer | Home and categories, search and filter, provider profile with services and availability, booking flow, confirmation, My Bookings (cancel and reschedule), notifications and settings, English/Amharic |
| Provider | Onboarding, business profile, services (add, edit, delete), weekly availability, bookings (accept, reject, complete), instant-booking switch |
| Admin | Overview, reports, users, businesses, verification, categories, bookings, settings |

The app calls 33 endpoints on port 3000: `/auth/*`, `/categories`, `/providers/*`, `/bookings`, `/me/*`, `/admin/*`.
Errors look like `{ error, code, details }` (codes include `OTP_INVALID`, `OTP_EXPIRED`, `OTP_COOLDOWN`). Login token is sent as `Bearer`. OTP has a mock mode (`delivery: 'mock'`).

> **Progress (2026-12-09):** the backend rebuild is complete: foundation, login, categories and providers, time slots, bookings and notifications, and admin. Next: wiring the app to it. See the README for the overall percentage.

## 1. Lost in the format
1. The backend server: 33 endpoints, OTP login, rules for bookings and time slots
2. The database and all its data
3. Original Android/iOS project settings (defaults restored; you only had small changes)
4. Tests (`test/`)
5. Git history (probably none)

## 2. Errors, bugs and risks
1. 63 deprecation notes (`material.dart` → `material_ui`), safe for now
2. Expired login isn't handled: the refresh token is saved but never used, and nothing happens on a 401
3. Release builds can't reach the server: the API URL is `http://`, which Android blocks in release builds
4. Without `--dart-define=API_URL`, the address defaults to `10.0.2.2`, which only works in the emulator
5. Provider calendar shows fake data (hardcoded customers like "Abebech Tadesse", `provider_calendar_screen.dart:105`)
6. The calendar's "Day off" switch saves nothing
7. Leftover dev code: mock booking in `tab_screens.dart:343`, "Selected …" message in `home_screen.dart:192`
8. OTP in mock mode: no real SMS

## 3. Half done
1. Reviews: the screen exists, but nothing loads them and customers can't write one
2. Favorites are saved only on the phone (`favorite_storage.dart`)
3. Profile photo is fake (`mock://photo.jpg`, `profile_setup_screen.dart:145`): no picker, no upload
4. The customer's preferred area isn't saved
5. The calendar's "Working hours" and "Lunch/Break" rows do nothing (`provider_calendar_screen.dart:810, 817`)
6. Amharic is partial: provider, admin and login/OTP screens are English only (38 files)

## 4. "Coming soon" buttons
Provider:
1. Edit business details
2. Opening hours
3. Service area
4. Reviews page
5. Insights / analytics
6. Payouts
7. Verification details
8. Business support
9. New walk-in booking (`provider_root_shell.dart:392`)

Customer:
10. Edit profile
11. Help & support
12. Privacy policy
13. Terms of service
14. Tap phone to call, tap address to open the map

## 5. Missing entirely (needed before real users)
1. Payments (Telebirr, Chapa, CBE Birr)
2. Real SMS for OTP
3. Push notifications (Firebase)
4. Booking reminders
5. Image uploads (cover, service, profile photos)
6. Maps and "near me"
7. Hosting: server online, domain, HTTPS, database backups
8. Play Store setup: app name and icon, a real package name instead of `com.example.*`, signing key, privacy policy page
9. Crash and error reporting
10. Tests (app and backend): backend test setup done (real PostgreSQL, coverage gate in CI); app tests still missing

## 6. UI/UX
1. The calendar screen has its own hardcoded colors and a different style
2. Mixed language for Amharic users
3. Empty, loading and error states still need checking on provider and admin screens
4. The app name on the phone is probably `ethio_booking`, not "BookEthio"
5. Splash screen and launcher icon need checking
6. Accessibility: only 36 screen-reader labels or tooltips in the whole app
7. Admin screens need testing on small phones

## 7. Cleanup
1. Remove mock data and demo snackbars once the real versions exist
2. Move to `material_ui` later
3. One code style, `dart format`
4. ~~Git and a private GitHub repo from day one~~ ✅ done, plus CI, CodeQL, Dependabot and commit hooks

## Plan (one step at a time, quality first)
- **Step 0:** git and a private GitHub repo. Layout: `~/bookethio/app` and `~/bookethio/backend`. Waiting on: commit name and email (GitHub private email suggested), layout OK, `gh auth login`.
- **Step 1:** backend, built for real users: PostgreSQL, secure tokens, input checking, tests, mock SMS until a provider is chosen. In pieces: login → categories and providers → bookings → provider tools → admin. Each piece is tested against the real app.
- **Step 2:** fix login expiry, HTTPS and the server address (2.2–2.4)
- **Step 3:** a real provider calendar
- **Step 4:** reviews, profiles and photos
- **Step 5:** the "coming soon" buttons
- **Step 6:** Amharic everywhere
- **Step 7:** payments, SMS, push notifications
- **Step 8:** hosting and Play Store release

## Recovery folder
- `bookethio_app/`: the recovered project
- `apk/`: the APK pulled from the phone (keep it as a backup)
- `extracted/`: the unpacked APK (can be deleted)
- `bookethio_skeleton/`: blank Flutter project used for default folders (can be deleted)
- `tools/`: the extraction script
