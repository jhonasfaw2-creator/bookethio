# Backend Piece 5: Admin Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** the admin screens the app already has work against the real server:
- overview, reports, users, businesses, bookings and categories;
- every admin change is recorded in a tamper-resistant audit log;
- suspending an account logs that person out everywhere at once.

**Architecture:**
- New table `admin_audit_log`, append-only: a database trigger refuses `UPDATE` and `DELETE`.
- `modules/admin/` holds:
  - `audit.ts` with `recordAudit(tx, …)`, called inside the same transaction as every admin change;
  - `users.service.ts`, `businesses.service.ts`, `bookings.service.ts`, `categories.service.ts` and `overview.service.ts`;
  - `routes.ts`, where every route uses `requireAuth(deps, { roles: ['ADMIN'] })`.
- Admins are still created only by `pnpm admin:create` (piece 2). There is no route that makes anyone an admin.

**Tech Stack:** no new dependencies.

**Spec:** `docs/superpowers/specs/2026-12-08-backend-design.md` §9 (the 10 admin routes; "every admin change writes to `admin_audit_log`", "`totalRevenueETB` is the sum of `COMPLETED` bookings") and §8.1 (`admin_audit_log` columns).

## References

Each source was checked on 2026-12-09.

| Decision | Source | What it says |
|---|---|---|
| Every admin route checks the role on every request; anything not allowed is denied | [OWASP Authorization Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Authorization_Cheat_Sheet.html); [OWASP Developer Guide: access controls](https://devguide.owasp.org/04-design/02-web-app-checklist/07-access-controls) | An application "should be configured to deny access by default"; "force all requests to go through access control checks" |
| Record every action by an administrator | [OWASP Logging Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Logging_Cheat_Sheet.html) | Log "use of systems administrative privileges or access by application administrators including all actions by those users" |
| The audit log can't be edited or deleted | [OWASP Top 10 2025, A09 Security Logging & Alerting Failures](https://owasp.org/Top10/2025/A09_2025-Security_Logging_and_Alerting_Failures/) | Audit trails need "integrity controls to prevent tampering or deletion, such as append-only database tables" |
| A suspended account can't sign in until an admin restores it | [Cal.com help: account lockout](https://cal.com/help/security/account-lockout.md) | A locked user "cannot log in even with the correct password until an admin unlocks the account" |
| Suspending ends existing sessions immediately | [OWASP Session Management Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Session_Management_Cheat_Sheet.html) ("renew the session ID after any privilege level change"); [OWASP code review guide](https://wiki.owasp.org/index.php/Codereview-Session-Management) | Sessions should be ended when access changes, not left running |

**Not copied:**
- **No role management screen.** Granting admin through the API is a privilege-escalation risk. It stays a server command.
- **No separate admin login.** Big platforms often require SSO or 2FA for staff; that comes with hosting. Today an admin signs in with phone and code like everyone else.

## Global Constraints

- **Branch and commits:**
  - Branch `feat/backend-admin` from `main`.
  - Small Conventional Commits with lowercase subjects, authored by the owner, **no Co-Authored-By trailer**. Push after every commit.
  - PR, all checks green (GitGuardian included), then a local fast-forward, the suite on `main`, and push.
- **Guard:**
  - Every `/admin/*` route has `onRequest: requireAuth(deps, { roles: ['ADMIN'] })`.
  - A table-driven test calls all 10 routes as nobody (401), as a customer (403) and as a provider (403).
- **Audit:**
  - `admin_audit_log(id, admin_id FK users, action text, entity_type text, entity_id text, details jsonb, created_at)`.
  - Written by `recordAudit(tx, { adminId, action, entityType, entityId, details }, now)` **in the same transaction** as the change.
  - Actions:
    - `USER_SUSPENDED`, `USER_REACTIVATED`
    - `BUSINESS_STATUS_CHANGED`, with `details: { from, to }`
    - `CATEGORY_CREATED`
    - `CATEGORY_UPDATED`, with `details: { changed fields with before and after }`
  - A trigger `admin_audit_log_append_only` raises an error on `UPDATE` or `DELETE`. `TRUNCATE`, used by test resets, isn't affected.
  - No phones and no names in `details`, only ids and statuses.
- **Field names are the app's, exactly** (`app/lib/services/admin_api.dart`):
  - **Stats:** `totalUsers, activeBusinesses, totalBookings, pendingVerifications, totalRevenueETB, newUsersThisWeek, newBusinessesThisWeek`.
  - **User:** `id, name, phone, email, role, createdAt, isActive`.
    - `email` is always `""`: we have no emails.
    - Users with no role yet (mid-signup) are listed with `role: "CUSTOMER"`, as the app's parser falls back to that.
  - **Business:** `id, name, category, location, ownerName, phone, rating, bookingCount, status, registeredAt, description, ownerEmail, ownerPhone, services, workingHours`.
    - `category` is the category's name.
    - `ownerEmail` is `null`.
    - `services` items are `{ id, name, durationMins, priceETB, isActive }`, without deleted ones.
    - `workingHours` items are `{ dayOfWeek, openTime, closeTime, breakStart, breakEnd }` in `"HH:mm"`.
  - **Booking:** `id, reference, customerName, businessName, serviceName, amountETB, scheduledAt, status, customerPhone, providerPhone, durationMinutes, notes`.
    - The app knows only four statuses, so `IN_PROGRESS` is sent as `CONFIRMED` and `NO_SHOW` as `CANCELLED`.
    - The `status` filter maps the same way: `CONFIRMED` includes `IN_PROGRESS`, and `CANCELLED` includes `NO_SHOW`.
  - **Category:** `id, name, iconName, businessCount, isActive`.
  - **Activity** (`recentActivity`): `{ id, adminName, action, entityType, entityId, createdAt }`.
  - **Overview:** `{ stats, recentBookings (10 newest made), pendingBusinesses (10 oldest PENDING), recentActivity (10 newest) }`.
  - **Reports:** `{ stats, bookingStatuses: { pending, confirmed, completed, cancelled }, recentActivity (20 newest) }`. `bookingStatuses` uses the same four-status mapping.
- **Stat definitions:**
  - `totalUsers`: all users.
  - `activeBusinesses`: status `PENDING` or `APPROVED` with an active owner, the same rule as the public listing.
  - `pendingVerifications`: status `PENDING`.
  - `totalRevenueETB`: the sum of `price_santim` of `COMPLETED` bookings, as ETB.
  - `newUsersThisWeek` and `newBusinessesThisWeek`: created in the last 7 × 24 hours, by `deps.now`.
- **Lists:**
  - `q`: case-insensitive, literal match (escape `%`, `_` and `\`, as piece 3's `contains`):
    - users: on name or phone;
    - businesses: on name;
    - bookings: on reference, customer name or business name.
  - `limit` 1–200 (default 100) and `offset` ≥ 0, newest first.
  - An unknown `role` or `status` value is 400.
- **Suspending a user** (`PATCH /admin/users/:id/status { isActive }`):
  - In one transaction: set `is_active`, increment `token_version` (which kills access tokens on the next request), revoke all their refresh tokens, and audit.
  - Reactivating only sets `is_active` and audits.
  - An admin can't change their own status: 409 `CANNOT_CHANGE_SELF`.
  - Unknown id: 404 `NOT_FOUND`.
  - Setting the status it already has: 200, with no audit row.
  - Returns the user.
- **Business status** (`PATCH /admin/businesses/:id/status { status }`):
  - Any of `PENDING, APPROVED, REJECTED, SUSPENDED`.
  - Audited with `{ from, to }`; no audit row when unchanged.
  - Returns the business. Public visibility follows automatically (piece 3).
  - Existing bookings are not cancelled; see the Review Focus.
- **Categories:**
  - **Create:** `POST { name (1–40), iconName (1–40), nameAm? (≤ 40) }`. The id is `slugify(name)`; a duplicate id gives 409 `CATEGORY_EXISTS`. `nameAm` defaults to `""`, `sortOrder` to max + 1, and it starts active. Returns 201 with the category.
  - **Edit:** `PATCH { name?, iconName?, nameAm?, isActive? }`. Unknown id: 404. The id never changes.
  - Deactivating a category hides it from `GET /categories` and from new onboarding. Existing businesses stay listed.

## Review Focus

1. **A suspended customer with the app open:** their very next request is refused (401 `TOKEN_REVOKED` or 403 `ACCOUNT_DISABLED`), and their refresh token no longer works. Test in Task 2.
2. **An admin suspending themselves** (a misclick could lock out the only admin): refused with 409 `CANNOT_CHANGE_SELF`. Test in Task 2.
3. **Someone trying to rewrite history:** an `UPDATE` or `DELETE` on `admin_audit_log` fails in the database itself. Test in Task 1.
4. **A provider or customer calling any admin route,** including with an old admin token after being demoted: 403 every time, because roles are read from the database. Test in Task 7.
5. **A business suspended while it has upcoming bookings:** the bookings stay (customers can still see and cancel them) and the business disappears from search. Test in Task 3. *(Claude's call: no mass cancel in v1. Revisit with payments, when refunds are involved.)*

## File map

```
backend/src/db/schema.ts                         # Task 1: + adminAuditLog
backend/drizzle/0007_admin_audit_log.sql         # Task 1 (generated)
backend/drizzle/0008_audit_append_only.sql       # Task 1 (custom trigger)
backend/src/modules/admin/audit.ts               # Task 1
backend/src/modules/admin/schemas.ts             # Tasks 2–6
backend/src/modules/admin/users.service.ts       # Task 2
backend/src/modules/admin/businesses.service.ts  # Task 3
backend/src/modules/admin/bookings.service.ts    # Task 4
backend/src/modules/admin/categories.service.ts  # Task 5
backend/src/modules/admin/overview.service.ts    # Task 6
backend/src/modules/admin/routes.ts              # Tasks 2–6
backend/test/contract/admin.contract.ts          # Tasks 2–6
backend/test/helpers/admin.ts                    # Task 2: adminToken()
```

---

### Task 1: Audit log table, append-only trigger and `recordAudit`

**Interfaces:**
- **Produces:**
  - `adminAuditLog` table and `AdminAuditEntry` type.
  - `recordAudit(exec: Executor, entry: { adminId: string; action: AuditAction; entityType: 'USER' | 'BUSINESS' | 'CATEGORY'; entityId: string; details?: Record<string, unknown> }, at: Date): Promise<void>`.
  - `AuditAction = 'USER_SUSPENDED' | 'USER_REACTIVATED' | 'BUSINESS_STATUS_CHANGED' | 'CATEGORY_CREATED' | 'CATEGORY_UPDATED'`.
  - `recentActivity(db, limit): Promise<ActivityItem[]>`, which joins the admin's name.

- [ ] **Step 1: Write the failing tests** (`audit.test.ts`, real DB):
  - `recordAudit` inserts a row with the given fields and `createdAt = at`.
  - `recentActivity` returns the newest first, with `adminName`.
  - A raw `update admin_audit_log set action = 'X'` rejects, and the error message contains `append-only`. A raw `delete` also rejects.
  - `resetDb` (truncate) still empties the table.
- [ ] **Step 2:** Run `pnpm vitest run src/modules/admin/audit.test.ts`. Expected: FAIL.
- [ ] **Step 3: Implement.**
  - Table, then `pnpm db:generate --name admin_audit_log`.
  - Create the custom migration with `pnpm drizzle-kit generate --custom --name audit_append_only`. Body:
    ```sql
    CREATE FUNCTION admin_audit_log_append_only() RETURNS trigger LANGUAGE plpgsql AS $$
    BEGIN RAISE EXCEPTION 'admin_audit_log is append-only'; END $$;
    --> statement-breakpoint
    CREATE TRIGGER admin_audit_log_append_only BEFORE UPDATE OR DELETE ON admin_audit_log
      FOR EACH ROW EXECUTE FUNCTION admin_audit_log_append_only();
    ```
- [ ] **Step 4:** Run the same command, then `pnpm typecheck && pnpm lint`. Expected: PASS and clean.
- [ ] **Step 5: Commit:** `feat(db): add an append-only admin audit log`.

### Task 2: Users: `GET /admin/users`, `PATCH /admin/users/:id/status`

**Interfaces:**
- **Consumes:** `recordAudit`.
- **Produces:** `test/helpers/admin.ts` with `adminUser(t): Promise<{ user, token }>`, `AdminUsersService.list(query)` and `AdminUsersService.setActive(admin, id, isActive)`. Routes are registered in `modules/admin/routes.ts` (`adminRoutes(app, deps)`, added to `app.ts`).

- [ ] **Step 1: Write the failing tests** (`admin-users.test.ts`):
  - **List:**
    - Newest first; matches the contract; `email === ""`.
    - `q` matches part of a name and part of a phone, and `q=%` matches literally.
    - `role=PROVIDER` filters; `role=OWNER` gives 400.
    - A mid-signup user shows `role: "CUSTOMER"`.
    - `limit=1` returns one.
  - **Suspend:**
    - Returns `isActive: false`.
    - The user's old access token now gives 401 or 403 on `GET /me/notifications`.
    - Their refresh token gives 401 on `POST /auth/refresh`.
    - One `USER_SUSPENDED` audit row with `entityId` equal to the user id.
  - **Reactivate:** they can sign in again with the OTP flow, and a `USER_REACTIVATED` row is written.
  - **Same status again:** 200 and no new audit row.
  - **Edge cases:** own id gives 409 `CANNOT_CHANGE_SELF`; an unknown uuid or `nope` gives 404; `{ isActive: "no" }` gives 400.
- [ ] **Step 2:** Run `pnpm vitest run src/modules/admin`. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the same command. Expected: PASS.
- [ ] **Step 5: Commit:** `feat(admin): list users and suspend or restore accounts`.

### Task 3: Businesses: `GET /admin/businesses`, `PATCH /admin/businesses/:id/status`

- [ ] **Step 1: Write the failing tests** (`admin-businesses.test.ts`):
  - **List:**
    - Includes `SUSPENDED` and `REJECTED` businesses (unlike the public list), newest first.
    - Each business has its category name, owner name and phone, `bookingCount` (all bookings), its services without deleted ones, and `workingHours` in `"HH:mm"`.
    - Filters `status` and `q` work.
  - **Status changes:**
    - `APPROVED` makes `isVerified` true on `GET /providers/:id`.
    - `SUSPENDED` makes it vanish from `GET /providers`, while an upcoming booking stays in the customer's `GET /me/bookings` and can still be cancelled (Review Focus 5).
    - Each change writes a `BUSINESS_STATUS_CHANGED` row with `{ from, to }`; the same status again writes none.
  - **Edge cases:** an unknown id gives 404; `status: "DELETED"` gives 400.
- [ ] **Step 2:** Run `pnpm vitest run src/modules/admin`. Expected: the new tests FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the same command. Expected: PASS.
- [ ] **Step 5: Commit:** `feat(admin): review businesses and change their status`.

### Task 4: Bookings: `GET /admin/bookings`

- [ ] **Step 1: Write the failing tests** (`admin-bookings.test.ts`):
  - All businesses' bookings, newest `scheduledAt` first, matching the contract.
  - `IN_PROGRESS` is sent as `CONFIRMED` and `NO_SHOW` as `CANCELLED`.
  - `status=CONFIRMED` includes `IN_PROGRESS`; `status=CANCELLED` includes `NO_SHOW`.
  - `q` matches a reference, a customer name and a business name.
  - `amountETB` is the copied price.
  - `providerPhone` is the business phone.
- [ ] **Step 2:** Run `pnpm vitest run src/modules/admin`. Expected: the new tests FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the same command. Expected: PASS.
- [ ] **Step 5: Commit:** `feat(admin): list every booking`.

### Task 5: Categories: `GET`/`POST /admin/categories`, `PATCH /admin/categories/:id`

- [ ] **Step 1: Write the failing tests** (`admin-categories.test.ts`):
  - **List:** includes inactive categories, in `sortOrder`, with `businessCount` counting businesses in each.
  - **Create:**
    - `{ name: "Tutoring", iconName: "school" }` gives 201 with id `tutoring`, active, sorted last.
    - It appears in public `GET /categories` and can be used in onboarding.
    - A `CATEGORY_CREATED` row is written.
    - Creating `Tutoring` again gives 409 `CATEGORY_EXISTS`.
  - **Deactivate** (`PATCH { isActive: false }`):
    - Gone from public `GET /categories`.
    - Onboarding with it gives 400 `details.categoryId`.
    - Existing businesses in it are still listed.
    - A `CATEGORY_UPDATED` row is written with `{ isActive: { from: true, to: false } }`.
  - **Edge cases:** an unknown id gives 404; `{ name: "" }` gives 400.
- [ ] **Step 2:** Run `pnpm vitest run src/modules/admin`. Expected: the new tests FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the same command. Expected: PASS.
- [ ] **Step 5: Commit:** `feat(admin): manage categories`.

### Task 6: `GET /admin/overview` and `GET /admin/reports`

- [ ] **Step 1: Write the failing tests** (`admin-overview.test.ts`). Fixture: 2 customers, 2 businesses (one `PENDING`, one `APPROVED`), and bookings in each status, two of them `COMPLETED` at 150 and 250 ETB.
  - **Stats are exact:**
    - `totalRevenueETB === 400`;
    - `pendingVerifications === 1`;
    - `activeBusinesses === 2`, and it drops to 1 after suspending one;
    - `newUsersThisWeek` counts only users created within 7 days. Move the clock forward 8 days and it's 0.
  - **Lists:** `recentBookings` has at most 10, newest first; `pendingBusinesses` holds only `PENDING`, oldest first.
  - **Activity:** `recentActivity` shows the admin's name after one suspension.
  - **Reports:** `bookingStatuses` counts with the four-status mapping and adds up to `totalBookings`.
  - Both parse with the contract.
- [ ] **Step 2:** Run `pnpm vitest run src/modules/admin`. Expected: the new tests FAIL.
- [ ] **Step 3:** Implement. One aggregate query per stat group, not a query per row.
- [ ] **Step 4:** Run the same command. Expected: PASS.
- [ ] **Step 5: Commit:** `feat(admin): add the overview and reports`.

### Task 7: Guard matrix, coverage, docs and merge

- [ ] **Step 1: Write the failing test** (`admin-guard.test.ts`). For each of the 10 routes (method, path, sample body):
  - no token gives 401;
  - a customer token gives 403;
  - a provider token gives 403;
  - a token issued while the user was an admin, then the role changed to `CUSTOMER` in the database, gives 403.
- [ ] **Step 2: Run the guard test.** Run `pnpm vitest run src/modules/admin/admin-guard.test.ts`. Expected: PASS. Every route was built with the guard, so this test pins the rule against future changes. A test that passes straight away is expected here; ledger it as such.
- [ ] **Step 3: Coverage.** `vitest.config.ts`: `src/modules/admin/**` at 90/90/85/90.
- [ ] **Step 4: Full check.** Run `pnpm typecheck && pnpm lint && pnpm test --coverage`. Expected: green.
- [ ] **Step 5: Docs.**
  - `backend/README.md`: an "Admin" section.
  - `docs/ENGINEERING-PRINCIPLES.md`: decisions 7 (deny by default), 8 (append-only audit log) and 9 (suspension ends sessions), with the References above.
  - Root `README.md`: step 1 is **done**, progress → **40%**.
  - `docs/ROADMAP.md`: the backend rebuild is complete.
- [ ] **Step 6: Merge.** Commit `docs: record admin and the finished backend`. Then the PR, the checks, a whole-branch self-review, the fast-forward merge, the suite on `main`, and push.
