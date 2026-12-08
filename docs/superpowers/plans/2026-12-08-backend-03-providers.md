# Backend Piece 3: Categories and Providers Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Providers can set up their business (details, services, weekly hours, days off) and customers can browse categories, search and filter providers, and open a provider's page with its services, all exactly as the app expects.

**Architecture:**
- New tables `categories`, `businesses`, `services`, `working_hours` and `days_off`, plus a migration that seeds the categories.
- `modules/categories/` and `modules/providers/`, each with routes, a service holding the rules, and Zod schemas. Provider routes split into `routes-me.ts` (the signed-in provider, `/providers/me/*`) and `routes-public.ts` (`/providers`, `/providers/:id`).
- Small shared helpers: `lib/money.ts` (ETB ⇄ santim), `lib/clock-time.ts` ("HH:mm" ⇄ minutes), `lib/slug.ts` (share-link slugs).
- Every rule is tested over HTTP against real PostgreSQL, with contract schemas that mirror the app's parsers.

**Tech Stack:** no new dependencies. Everything comes from pieces 1–2.

**Spec:** `docs/superpowers/specs/2026-12-08-backend-design.md`, §8.1 (tables), §8.6 (listing), §9 (endpoints), §15 (new businesses listed right away). Product decisions in `docs/BUSINESS-PLAN.md` (share links).

## Global Constraints

- Branch `feat/backend-providers` from `main`. Small Conventional Commits with lowercase subjects, authored by the owner, **no Co-Authored-By trailer**. Push after every commit. PR at the end; merge into `main` locally (fast-forward) once every check is green, GitGuardian included.
- **Guard:** attach `requireAuth` as `onRequest`. Every `/providers/me*` route requires role `PROVIDER` (`roles: ['PROVIDER']`).
- **Route order:** `/providers/me` must win over `/providers/:id`. Fastify matches static paths first; a test proves it.
- **Money:** stored as integer santim (`price_santim`), sent as `priceETB` numbers. `etbToSantim(x) = Math.round(x * 100)`. Price 0 to 1,000,000 ETB.
- **Times:**
  - Business `openTime` and `closeTime` are whole hours (0–24), as the app sends them.
  - Working hours are `"HH:mm"` on the wire, stored as minutes since midnight (`smallint`).
  - `dayOfWeek` is 0 (Sunday) to 6 (Saturday).
  - Days off are `"YYYY-MM-DD"` dates (`date` column).
- **Field names are the app's, exactly:**
  - Provider's own business (`ProviderBusinessModel.fromApi`): `id, businessName, categoryId, categoryName, categoryNameAm, location, fullAddress, status, ratingAvg, ratingCount, openTime, closeTime, logoUrl, coverUrl, gallery, acceptingBookings, instantBooking, phone, description, slug`.
  - Provider's services (`ProviderServiceModel.fromApi`): `id, name, description, durationMins, priceETB, isActive`.
  - Public list item (`ServiceProviderModel.fromApi`): `id, name, logoUrl, coverUrl, isVerified, rating, reviewCount, location, startingPriceETB, categoryId, categoryName, openTime, closeTime, slug`.
  - Public detail adds `description, phone, fullAddress, gallery, services` where each service is `{ id, name, description, durationMinutes, priceETB }`. **Note `durationMinutes` here and `durationMins` on provider routes**; the app's two models differ.
  - Categories: `{ categories: [{ id, name, nameAm, iconName }] }`.
- **Visibility (§15):**
  - Public routes show businesses with status `PENDING` or `APPROVED`, whose owner `is_active`, that have at least one active service.
  - `isVerified` is `status === 'APPROVED'`.
  - `SUSPENDED` and `REJECTED` businesses are hidden; their detail is 404 `NOT_FOUND`.
- **Listing (§8.6):**
  - `q` matches the business name or any active service name, case-insensitive, **literal** (escape `%`, `_` and `\`).
  - `category` matches the category id exactly.
  - `location` is a case-insensitive *contains* match, because the app sends `Bole` while businesses store `Bole, Addis Ababa`.
  - `sort`:
    - `recent`: approved first, then newest
    - `rating`: `rating_avg` desc, then `rating_count` desc, then newest
    - `price`: starting price asc
    - `popular`: `rating_count` desc, then newest. The app's home screen sends this.
  - Unknown sorts are a 400.
  - `limit` 1–50 (default 20), `offset` ≥ 0 (default 0). Response `{ providers, total }`, where `total` counts every match.
- **Errors the app can show:** 404 `BUSINESS_NOT_FOUND` from `GET`/`PATCH /providers/me` when the provider has no business yet; 409 `BUSINESS_EXISTS` from a second `POST /providers/me`; 400 `VALIDATION_ERROR` with `details.<field>` for bad input, including an unknown or inactive `categoryId`.
- **The app sends every provider through onboarding on every login** (`profile_setup_screen.dart` → `ProviderOnboardingScreen`). The server must refuse the second create without touching the first business. The app fix (skip onboarding when `GET /providers/me` succeeds) is for the app-wiring days, not this piece.
- **Share slug:** generated once at creation from the business name (lowercase ASCII letters, digits and single hyphens, at most 40 characters). Falls back to `business` when the name has no ASCII letters (e.g. Amharic). A `-xxxx` random suffix is added on collision. It never changes on rename, so printed QR codes keep working.
- **Media URLs** (`logoUrl`, `coverUrl`, `gallery` items) are any string up to 500 characters, at most 10 gallery items. Real uploads come later; the app sends `mock://…` placeholders today.

## Review Focus

1. **A returning provider re-runs onboarding** (the app does this on every login): the second `POST /providers/me` gets 409 `BUSINESS_EXISTS`, and the first business, its services and hours are unchanged. Test in Task 3.
2. **Prices like `150.5` or `0.1 + 0.2`** are stored as exact santim and returned as the same ETB number. A float sum must never become `0.30000000000000004`. Test in Task 4.
3. **A suspended business, or one whose owner is disabled,** disappears from the list and its detail is 404, while the owner still sees it via `/providers/me`. Test in Task 6.
4. **A deleted service** disappears from the provider's list and the public detail, and the starting price is recomputed. The row is kept (soft delete) for booking history. Tests in Tasks 4 and 6.
5. **Search text containing `%`, `_`, quotes or Amharic** is matched literally and case-insensitively, with no 500. Test in Task 6.

## File map

```
backend/src/db/schema.ts                          # Task 1: + categories, businesses, services, working_hours, days_off
backend/drizzle/0002_providers.sql                # Task 1 (generated)
backend/drizzle/0003_seed_categories.sql          # Task 1 (custom migration)
backend/src/lib/money.ts                          # Task 1
backend/src/lib/clock-time.ts                     # Task 1
backend/src/lib/slug.ts                           # Task 1
backend/src/modules/categories/{routes,service}.ts      # Task 2
backend/src/modules/providers/schemas.ts          # Tasks 3–6
backend/src/modules/providers/business.service.ts # Task 3: create, get, update own business
backend/src/modules/providers/services.service.ts # Task 4: own services CRUD
backend/src/modules/providers/hours.service.ts    # Task 5: working hours + days off
backend/src/modules/providers/public.service.ts   # Task 6: listing + detail
backend/src/modules/providers/routes-me.ts        # Tasks 3–5
backend/src/modules/providers/routes-public.ts    # Task 6
backend/test/helpers/providers.ts                 # Task 3: createBusiness() fixture
backend/test/contract/providers.contract.ts       # Tasks 2–6: app-shaped response schemas
backend/src/cli/seed-demo.ts                      # Task 7
```

---

### Task 1: Tables, category seed and helpers

**Files:**
- Modify: `backend/src/db/schema.ts`, `backend/test/helpers/db.ts` (keep the `categories` seed on reset)
- Create: `backend/drizzle/0002_providers.sql` (`pnpm db:generate`), `backend/drizzle/0003_seed_categories.sql` (`pnpm drizzle-kit generate --custom --name seed_categories`), `backend/src/lib/money.ts`, `backend/src/lib/clock-time.ts`, `backend/src/lib/slug.ts`
- Test: `backend/src/db/providers-schema.test.ts`, `backend/src/lib/money.test.ts`, `backend/src/lib/clock-time.test.ts`, `backend/src/lib/slug.test.ts`

**Interfaces:**
- Produces:
  - Tables:
    - `categories`: `id text pk`, `name`, `name_am`, `icon_name`, `is_active bool default true`, `sort_order int`.
    - `businesses`:
      - `id uuid pk`, `owner_id uuid unique → users (cascade)`, `slug text unique`
      - `name`, `category_id → categories`, `phone`, `location`, `full_address null`, `description null`
      - `logo_url null`, `cover_url null`, `gallery text[] default '{}'`
      - `open_time smallint`, `close_time smallint`
      - `status business_status default 'PENDING'`, `instant_booking bool default false`, `accepting_bookings bool default true`
      - `rating_avg numeric(2,1) default 0`, `rating_count int default 0`
      - `created_at`, `updated_at`
      - `business_status` enum: `PENDING | APPROVED | REJECTED | SUSPENDED`.
    - `services`: `id uuid pk`, `business_id → businesses (cascade)`, `name`, `description null`, `duration_mins smallint`, `price_santim int`, `is_active bool default true`, `deleted_at null`, `created_at`, `updated_at`.
    - `working_hours`: `business_id`, `day_of_week smallint`, `open_min`, `close_min`, `break_start_min null`, `break_end_min null`; pk `(business_id, day_of_week)`; check constraints `0 ≤ day ≤ 6`, `open < close`, break both-or-neither and inside open..close.
    - `days_off`: `business_id`, `date date`, `reason null`; pk `(business_id, date)`.
  - Types `Category`, `Business`, `Service`, `WorkingHour`, `DayOff`, `BusinessStatus`.
  - `export const etbToSantim = (etb: number) => number` and `santimToEtb(santim: number): number`
  - `export function hhmmToMinutes(s: string): number | null` (`"00:00"`–`"24:00"`, else null) and `minutesToHhmm(m: number): string`
  - `export function slugify(name: string): string`
- Seed (`0003`), `id / name / name_am / icon_name / sort_order`, Amharic as in the app's `mock_data.dart`:
  - `barber / Barber / የወንድ ፀጉር / barber / 1`
  - `beauty / Beauty / ውበት / beauty / 2`
  - `fitness / Fitness / አካል ብቃት / fitness / 3`
  - `medical / Medical / ሕክምና / medical / 4`
  - `auto / Auto / ተሽከርካሪ / auto / 5`
  - `photography / Photography / ፎቶግራፍ / photography / 6`
  - `cleaning / Cleaning / ጽዳት / cleaning / 7`
  - `moving / Moving / ማሸጋገር / moving / 8`

  Inserted with `ON CONFLICT (id) DO NOTHING`.

- [ ] **Step 1: Write the failing tests:**
  - The 8 seeded categories exist, ordered `barber … moving`.
  - A second business for the same owner violates the unique constraint.
  - A working-hours row with `open_min >= close_min`, or with only a break start, is rejected by the database.
  - `etbToSantim(150.5) === 15050`, `etbToSantim(0.1 + 0.2) === 30`, `santimToEtb(15050) === 150.5`.
  - `hhmmToMinutes('08:30') === 510`, `'24:00' → 1440`, `'24:30'`, `'8:3'`, `'ab:cd'` → null, `minutesToHhmm(510) === '08:30'`.
  - `slugify('Bole Barber Studio!') === 'bole-barber-studio'`, `slugify('ቆንጆ ሳሎን') === 'business'`, `slugify('  A--B  ') === 'a-b'`, and a 60-character name gives ≤ 40 characters without a trailing hyphen.
- [ ] **Step 2:** Run `pnpm test src/db src/lib`. Expected: FAIL (missing modules and tables).
- [ ] **Step 3:** Add the tables, generate `0002`, write `0003`, and implement the helpers. `resetDb` must keep the `categories` rows: truncate every other table, then re-run the seed insert.
- [ ] **Step 4:** Run `pnpm test`. Expected: PASS, with all earlier tests still green.
- [ ] **Step 5:** Commit `feat(backend): provider tables, category seed and helpers` and push.

### Task 2: `GET /categories`

**Files:**
- Create: `backend/src/modules/categories/routes.ts`, `backend/src/modules/categories/service.ts`, `backend/test/contract/providers.contract.ts`
- Modify: `backend/src/app.ts`
- Test: `backend/src/modules/categories/categories.test.ts`

**Interfaces:**
- Produces: `GET /categories`, public, returns 200 `{ categories: [{ id, name, nameAm, iconName }] }` for active categories in `sort_order`. Exports `categoryRoutes(app, deps)`, `categoriesContract`, and `findActiveCategory(db, id): Promise<Category | undefined>` (used by Task 3).

- [ ] **Step 1: Failing tests:**
  - 200 with 8 items matching `categoriesContract`, in order, Amharic included.
  - A category set `is_active = false` is left out.
  - No token needed.
- [ ] **Step 2:** Run the test. Expected: FAIL (404).
- [ ] **Step 3:** Implement and register.
- [ ] **Step 4:** Run the test. Expected: PASS.
- [ ] **Step 5:** Commit `feat(backend): list categories` and push.

### Task 3: Provider's own business: `POST`, `GET` and `PATCH /providers/me`

**Files:**
- Create: `backend/src/modules/providers/schemas.ts`, `business.service.ts`, `routes-me.ts`, `backend/test/helpers/providers.ts`
- Modify: `backend/src/app.ts`, `backend/test/contract/providers.contract.ts` (add `myBusinessContract`)
- Test: `backend/src/modules/providers/my-business.test.ts`

**Interfaces:**
- Consumes: `requireAuth`, `authOf`, `findActiveCategory`, `etbToSantim`, `hhmmToMinutes`, `slugify`, `requirePhone` (from `modules/auth/service.ts`).
- Produces:
  - `POST /providers/me`, body as `ProviderApi.createBusiness` sends it:
    - `businessName` (2–80, trimmed), `categoryId`, `phone` (normalized like login), `location` (2–120)
    - `description?` (≤1000), `fullAddress?` (≤200), `logoUrl?`, `coverUrl?`, `gallery?`
    - `openTime?` (0–23, default 8), `closeTime?` (1–24, default 20, must be greater than `openTime`)
    - `services?`: up to 50 items of `{ name, durationMins 5–480, priceETB, description? }`
    - `workingHours?`: up to 7 items of `{ dayOfWeek, openTime, closeTime, breakStart?, breakEnd? }`, with unique days
    - `daysOff?`: `{ date, reason? }`

    Creates everything in one transaction and returns **201** with the business (`myBusinessContract`). If `workingHours` is missing or empty, Monday–Saturday rows are created from `openTime`–`closeTime`.
  - `GET /providers/me` returns 200 with the business, or 404 `BUSINESS_NOT_FOUND`.
  - `PATCH /providers/me`: every create field except `services`, `workingHours` and `daysOff` is optional, plus `instantBooking?` and `acceptingBookings?`. Returns 200 with the business, or 404 `BUSINESS_NOT_FOUND`. The slug never changes.
  - `class BusinessService { create(owner: User, body); getMine(owner: User): Promise<Business>; updateMine(owner: User, body) }`. `getMine` throws `BUSINESS_NOT_FOUND`; Tasks 4 and 5 use it to find the caller's business.
  - Test helper `createBusiness(t, opts?) → { owner, token, business }`, which creates a PROVIDER user with a business and one 60-min 200 ETB service.

- [ ] **Step 1: Failing tests:**
  - Onboarding payload copied from `provider_onboarding_screen.dart`: `phone: '+251911223344'`, `location: 'Bole, Addis Ababa'`, `openTime: 8`, `closeTime: 20`, two services and Mon–Sat hours with a 13:00–14:00 break.
    - Returns 201, and the body matches `myBusinessContract`: `status: 'PENDING'`, `categoryName: 'Barber'`, `categoryNameAm: 'የወንድ ፀጉር'`, `acceptingBookings: true`, `instantBooking: false`, `slug: 'abebe-barber'`.
    - The database holds 2 services and 6 working-hour rows.
  - Second create → 409 `BUSINESS_EXISTS`; the first business's name, services and hours are unchanged (review focus #1).
  - Two businesses named "Abebe Barber" get different slugs, and the second matches `/^abebe-barber-[a-z0-9]{4}$/`.
  - `categoryId: 'nope'` → 400 `VALIDATION_ERROR` with `details.categoryId`. `closeTime <= openTime` → 400 with `details.closeTime`. Working hours with `breakStart` but no `breakEnd` → 400.
  - A CUSTOMER token → 403 `FORBIDDEN`. No token → 401.
  - `GET` before create → 404 `BUSINESS_NOT_FOUND`. `GET` after create → 200 with the same body.
  - `PATCH { businessName: 'New Name', acceptingBookings: false, instantBooking: true }` → 200 with the new values, `slug` unchanged.
  - `PATCH` with an empty body → 200, unchanged.
  - `GET /providers/me` is not treated as `/providers/:id` (route-order test).
- [ ] **Step 2:** Run the test. Expected: FAIL.
- [ ] **Step 3:** Implement. Map the unique-violation on `owner_id` to 409 `BUSINESS_EXISTS`. Retry the slug with a suffix on a unique-violation on `slug`, at most 5 times.
- [ ] **Step 4:** Run `pnpm test src/modules/providers`. Expected: PASS.
- [ ] **Step 5:** Commit `feat(backend): provider business onboarding and profile` and push.

### Task 4: Provider's services: `GET`/`POST /providers/me/services`, `PATCH`/`DELETE /providers/me/services/:id`

**Files:**
- Create: `backend/src/modules/providers/services.service.ts`
- Modify: `routes-me.ts`, `schemas.ts`, `providers.contract.ts` (add `myServiceContract`)
- Test: `backend/src/modules/providers/my-services.test.ts`

**Interfaces:**
- Produces:
  - `GET` returns `{ services: [...] }`: every non-deleted service, active or not, oldest first.
  - `POST { name, durationMins, priceETB, isActive?, description? }` returns 201 with the service.
  - `PATCH` takes any of those fields and returns 200 with the service.
  - `DELETE` returns 204 and sets `deleted_at` and `is_active = false`.
  - Another provider's service, a deleted one, or an id that isn't a UUID → 404 `NOT_FOUND`.
  - Service shape: `{ id, name, description, durationMins, priceETB, isActive }`.

- [ ] **Step 1: Failing tests:**
  - Create `{ name: 'Haircut', durationMins: 45, priceETB: 150.5 }` → 201 with `priceETB: 150.5` and `price_santim = 15050` in the DB.
  - Create with `priceETB: 0.1 + 0.2` → returned `priceETB === 0.3` (review focus #2).
  - `durationMins: 4` or `481`, `priceETB: -1`, and an empty name each give 400.
  - List shows active and inactive services, never deleted ones.
  - `PATCH { isActive: false }` → 200.
  - `DELETE` → 204; then the list no longer has it, `PATCH` on it gives 404, and the row still exists with `deleted_at` set (review focus #4).
  - Provider B can't read, edit or delete provider A's service (404).
  - A provider with no business gets 404 `BUSINESS_NOT_FOUND` on every route.
  - `DELETE` sent with `Content-Type: application/json` and no body (as the app sends it) → 204.
- [ ] **Step 2:** Run the test. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run `pnpm test src/modules/providers`. Expected: PASS.
- [ ] **Step 5:** Commit `feat(backend): provider services` and push.

### Task 5: Provider's hours: `GET`/`PUT /providers/me/availability`

**Files:**
- Create: `backend/src/modules/providers/hours.service.ts`
- Modify: `routes-me.ts`, `schemas.ts`
- Test: `backend/src/modules/providers/my-hours.test.ts`

**Interfaces:**
- Produces:
  - `GET` returns `{ workingHours: [{ dayOfWeek, openTime, closeTime, breakStart, breakEnd }], daysOff: [{ date, reason }] }`, with times as `"HH:mm"` or null, days sorted, and days off sorted by date. Only days off from today (Addis Ababa date) onward are returned.
  - `PUT { workingHours, daysOff }` replaces both in one transaction and returns 200 with the same shape as `GET`.
  - `export function addisToday(now: Date): string` (`YYYY-MM-DD` in Africa/Addis_Ababa), in `lib/clock-time.ts`.

- [ ] **Step 1: Failing tests:**
  - After the onboarding create, `GET` returns 6 days with `breakStart: '13:00'`.
  - `PUT` with the sheet's payload: Mon–Fri 08:30–19:00, `breakStart` and `breakEnd` sent as **null** (the sheet sends nulls when the break is off), and days off `[{ date: '2026-12-25', reason: 'Holiday' }, { date: '2026-12-20' }]` → 200. `GET` then returns exactly 5 days with null breaks and the days off sorted by date.
  - `PUT` with an empty `workingHours` → 200: closed every day.
  - Duplicate `dayOfWeek`, `openTime: '19:00'` with `closeTime: '08:00'`, a break outside opening hours, `date: '2026-02-30'` and `dayOfWeek: 7` each give 400 with `details`.
  - A duplicate date in `daysOff` is stored once.
  - A day off before today (using the test clock) is not returned by `GET`.
- [ ] **Step 2:** Run the test. Expected: FAIL.
- [ ] **Step 3:** Implement. Share the working-hours validation with Task 3's create (move it into `schemas.ts`).
- [ ] **Step 4:** Run `pnpm test src/modules/providers`. Expected: PASS.
- [ ] **Step 5:** Commit `feat(backend): provider working hours and days off` and push.

### Task 6: Public listing and detail: `GET /providers`, `GET /providers/:id`

**Files:**
- Create: `backend/src/modules/providers/public.service.ts`, `routes-public.ts`
- Modify: `backend/src/app.ts`, `schemas.ts`, `providers.contract.ts` (add `providerListContract`, `providerDetailContract`)
- Test: `backend/src/modules/providers/public-providers.test.ts`

**Interfaces:**
- Produces:
  - `GET /providers?q&category&location&sort&limit&offset` returns `{ providers, total }`.
  - `GET /providers/:id` returns the detail plus `services` (active, non-deleted, cheapest first), or 404 `NOT_FOUND` when hidden, missing, or the id isn't a UUID.
  - `startingPriceETB` is the minimum active service price.
  - `rating` and `reviewCount` come from `rating_avg` and `rating_count` (0 for now).

- [ ] **Step 1: Failing tests** (build 4–5 businesses with `createBusiness`):
  - The list matches `providerListContract`, and `total` counts every match.
  - `limit=2&offset=2` returns the right page.
  - `limit=51` → 400. `sort=popular` → 200. `sort=nope` → 400.
  - `category=barber` returns only barbers. `location=bole` matches `Bole, Addis Ababa`.
  - `q=fade` finds a business by its service name "Skin Fade"; `q=FADE` does too.
  - `q=%`, `q=_`, `q=O'Neil` and `q=ቆንጆ` → 200 with literal matches only (review focus #5).
  - `sort=price` orders by `startingPriceETB`.
  - `sort=recent` puts an `APPROVED` business before a newer `PENDING` one.
  - `sort=rating` orders by `rating_avg`, set directly in the DB.
  - Detail matches `providerDetailContract`, with services using `durationMinutes`, cheapest first, and `isVerified` true only when `APPROVED`.
  - Set a business `SUSPENDED`, and in another test disable its owner's account: it's gone from the list and the detail is 404, but the owner's `GET /providers/me` still returns 200 (review focus #3).
  - A business whose only service is deleted is hidden. A business with two services, after deleting the cheaper one, shows the other's price as `startingPriceETB` (review focus #4).
  - `GET /providers/not-a-uuid` → 404 `NOT_FOUND`.
  - No token needed.
- [ ] **Step 2:** Run the test. Expected: FAIL.
- [ ] **Step 3:** Implement with one SQL query for the list:
  - starting price from a lateral or grouped subquery over active services
  - `count(*) over ()` for `total`
  - `ILIKE` with `escape '\'` on escaped input
- [ ] **Step 4:** Run `pnpm test`. Expected: PASS.
- [ ] **Step 5:** Commit `feat(backend): public provider listing and detail` and push.

### Task 7: Demo data, docs, progress, merge

**Files:**
- Create: `backend/src/cli/seed-demo.ts`, `backend/src/cli/seed-demo.test.ts`
- Modify: `backend/package.json` (`"db:seed-demo": "tsx --env-file-if-exists=.env src/cli/seed-demo.ts"`), `backend/vitest.config.ts` (add `src/modules/providers/**` and `src/modules/categories/**` to the 90/90/85/90 thresholds), `backend/README.md`, `README.md`, `docs/ROADMAP.md`

**Interfaces:**
- Produces: `seedDemo(db): Promise<{ businesses: number }>`, which creates 6 demo providers (phones `+25191100000[1-6]`) across barber, beauty, fitness, medical and auto in Bole, Kazanchis and Piassa, each with 2–3 services and Mon–Sat hours. Idempotent: running it twice creates nothing new. **Refuses to run when `NODE_ENV=production`.**

- [ ] **Step 1: Failing tests:** `seedDemo` twice → 6 businesses both times; `GET /providers` then lists 6.
- [ ] **Step 2:** Run the test. Expected: FAIL.
- [ ] **Step 3:** Implement. Then run it for real with `pnpm db:seed-demo` against the dev database and check `curl localhost:3000/providers?location=Bole` by hand.
- [ ] **Step 4:** Run `pnpm lint && pnpm typecheck && pnpm test:coverage`. Expected: all green, thresholds met.
- [ ] **Step 5:** Docs:
  - `backend/README.md`: a "Providers and categories" section with the endpoint list and error codes, and `pnpm db:seed-demo`.
  - `README.md`: step 1 at `🟡 Pieces 1–3/5 done`, overall **22%**, a "Done so far" line.
  - `docs/ROADMAP.md`: progress note.
- [ ] **Step 6:** Commit `feat(backend): demo data command, provider docs and progress` and push. Open the PR, watch every check until green, do the final review, then fast-forward `main`, run the full suite on `main`, and push `main`.
