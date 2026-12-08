# Backend Piece 2: Login (Phone + OTP) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The app's whole login flow works against the new server: phone → OTP → choose account type → profile → signed in. It adds token refresh, logout, an auth guard for every later route, and a command to create the first admin.

**Architecture:**
- `modules/auth/` holds the routes, a service with the rules, and Zod schemas.
- `lib/auth/` holds the reusable pieces: OTP and token crypto, JWT signing and verification, and the `requireAuth` guard later pieces use.
- SMS goes through an `SmsSender` interface; only `MockSmsSender` exists for now.
- Time comes from an injectable `now()`, so expiry is tested without waiting.
- Every rule is tested over HTTP against real PostgreSQL.

**Tech Stack:** adds jose 6.3.0 (JWT). Everything else comes from piece 1.

**Spec:** `docs/superpowers/specs/2026-12-08-backend-design.md`, §4 (constraints), §7 (authentication) and §8.1 (tables).

## Global Constraints

- Branch `feat/backend-auth` from `main`. Small Conventional Commits, authored by the owner, with **no Co-Authored-By trailer**. Push after every commit. PR at the end; merge into `main` locally once every check is green, GitGuardian included.
- **Phones:** only Ethiopian E.164, `^\+251[79]\d{8}$`. The app normalizes before sending; the server also normalizes `09…`, `07…`, `9…`, `2519…` with the same rules as `AuthService.normalizeEthiopianPhone`.
- **OTP:** 6 digits, from `crypto.randomInt`. Only an HMAC-SHA256 is stored, keyed by `JWT_SECRET`, over `otp:<phone>:<code>`, and compared with `timingSafeEqual`.
- **OTP timing:**
  - a code lives 5 minutes
  - a phone can request one every 30 s (the app's countdown is 30 s)
  - at most 5 codes per phone per hour
  - at most 5 wrong guesses per code
- **Error codes the app maps:** `OTP_INVALID`, `OTP_MAX_ATTEMPTS`, `OTP_EXPIRED`, `OTP_NONE`, `OTP_COOLDOWN`. Use exactly these strings.
- **Response shape** for verify, complete-profile and refresh (parsed by `AuthSession.fromApi`):
  ```json
  { "user": { "id": "uuid", "phone": "+2519…", "role": "CUSTOMER|PROVIDER|ADMIN", "name": "…|null",
              "photoUrl": "…|null", "isNewUser": true|false },
    "tokens": { "accessToken": "…", "refreshToken": "…" } }
  ```
  `role` must always be a non-null string; the app does `user['role'] as String`. A user who hasn't chosen a role yet is sent as `"CUSTOMER"` with `isNewUser: true`.
- **The app calls complete-profile after every login, for returning users too** (`otp_screen.dart` always pushes `AccountTypeScreen`). The server's stored role wins:
  - **No role yet:** the requested role is saved. `CUSTOMER` or `PROVIDER` only; `ADMIN` is refused with 403 `ROLE_NOT_ALLOWED`.
  - **Role `CUSTOMER`, requests `PROVIDER`:** upgraded to `PROVIDER` (a customer starting a business; one-way).
  - **Every other case,** including admins and providers who tap "Customer": the stored role is kept and returned, so the app routes them to the right place.
  - Name and photo are updated each time.
- **`photoUrl`:** any string of up to 500 characters. The app currently sends `mock://photo.jpg`; real uploads come in step 4.
- **Tokens:**
  - Access token: a JWT (HS256) with `sub` = user ID, `role`, `tv` = token version and `scope` (`full`, or `onboarding` before a role is chosen). Lifetime is `config.accessTokenTtl` (30d).
  - Refresh token: 32 random bytes as base64url, stored as a SHA-256 hash, lifetime `config.refreshTokenTtl` (60d).
  - Refresh tokens rotate: each one works once, and reusing one revokes its whole family.
- **Auth failures:**
  - 401 `UNAUTHORIZED` (no or bad token), 401 `TOKEN_EXPIRED`, 401 `TOKEN_REVOKED` (token version changed)
  - 403 `ACCOUNT_DISABLED`, 403 `PROFILE_INCOMPLETE` (onboarding token on a full route), 403 `FORBIDDEN` (wrong role)
- **Rate limits by IP stay generous:** many Ethiopian mobile users share one public IP behind the carrier (CGNAT), so the strict limits are per phone. OTP routes get 30 requests per minute per IP.
- **Logs:** never the code or the full phone. Use `maskPhone`. The one exception is `MockSmsSender`, which logs the code: its whole job is showing the code in development, and config already refuses mock SMS in production.

## Review Focus

1. **Two verify requests at the same moment with the right code:** exactly one succeeds; the other gets `OTP_NONE`. The code is consumed atomically. Test in Task 5.
2. **Wrong-code guesses racing past the 5-attempt limit:** attempts are counted atomically in SQL, so there are never more than 5 real comparisons. Test in Task 5.
3. **A returning admin or provider who taps "Customer"** keeps their role, and the response says so. Test in Task 6.
4. **A token issued before an account is disabled, or before its token version changes,** stops working immediately (401/403). Test in Task 6.
5. **Phone sent in local form** (`0911223344`) behaves exactly like `+251911223344`: same user, same cooldown. Test in Task 4.

## File map

```
backend/src/db/schema.ts                     # Task 1: users, otp_codes, refresh_tokens
backend/drizzle/0001_auth.sql                # Task 1 (generated)
backend/test/helpers/db.ts                   # Task 1: resetDb()
backend/src/lib/phone.ts                     # Task 2
backend/src/lib/auth/crypto.ts               # Task 2: OTP + refresh-token crypto
backend/src/lib/auth/jwt.ts                  # Task 3
backend/src/lib/sms.ts                       # Task 3: SmsSender, MockSmsSender
backend/src/modules/auth/schemas.ts          # Tasks 4–7
backend/src/modules/auth/service.ts          # Tasks 4–7: rules, no HTTP
backend/src/modules/auth/routes.ts           # Tasks 4–7
backend/src/lib/auth/guard.ts                # Task 6: requireAuth
backend/src/cli/create-admin.ts              # Task 8
test/contract/auth.contract.ts               # Task 5: app-shaped response schema
```

---

### Task 1: Auth tables

**Files:**
- Modify: `backend/src/db/schema.ts`
- Create: `backend/drizzle/0001_auth.sql` (via `pnpm db:generate --name auth`), `backend/test/helpers/db.ts`
- Test: `backend/src/db/schema.test.ts`

**Interfaces:**
- Produces:
  - Table `users`:
    - `id` uuid pk default `gen_random_uuid()`
    - `phone` text unique not null
    - `name` text, `photoUrl` text
    - `role` enum `user_role` (`CUSTOMER`, `PROVIDER`, `ADMIN`), nullable
    - `isActive` boolean not null default true
    - `tokenVersion` integer not null default 0
    - `createdAt`, `updatedAt` timestamptz not null default now()
  - Table `otpCodes`:
    - `id` uuid pk
    - `phone` text not null
    - `codeHash` text not null
    - `expiresAt` timestamptz not null
    - `attempts` integer not null default 0
    - `consumedAt` timestamptz
    - `createdAt` timestamptz not null default now()
    - index `(phone, created_at)`
  - Table `refreshTokens`:
    - `id` uuid pk
    - `userId` uuid fk → users, on delete cascade
    - `tokenHash` text unique not null
    - `familyId` uuid not null
    - `expiresAt` timestamptz not null
    - `revokedAt` timestamptz
    - `replacedBy` uuid
    - `createdAt` timestamptz not null default now()
    - indexes `(user_id)` and `(family_id)`
  - Exported types `User = typeof users.$inferSelect` and `Role = 'CUSTOMER' | 'PROVIDER' | 'ADMIN'`.
  - `resetDb(db: Db): Promise<void>` truncates every app table with `RESTART IDENTITY CASCADE`.

- [ ] **Step 1:** `git switch -c feat/backend-auth`. Write `schema.test.ts`:
  - inserting two users with the same phone rejects with a unique violation (Postgres code `23505`)
  - deleting a user deletes their `refresh_tokens` rows
  - a new user has `isActive = true`, `tokenVersion = 0`, `role = null`
- [ ] **Step 2:** Run `pnpm test src/db/schema.test.ts`. Expected: FAIL (no `users` export).
- [ ] **Step 3:** Define the tables in `schema.ts`, run `pnpm db:generate --name auth`, and read the SQL to check it matches the interface above. Write `resetDb`.
- [ ] **Step 4:** Run `pnpm test`. Expected: all pass (global setup applies `0001_auth.sql`).
- [ ] **Step 5:** Commit `feat(backend): users, OTP codes and refresh tokens tables` and push.

---

### Task 2: Phone and auth crypto helpers

**Files:**
- Create: `backend/src/lib/phone.ts`, `backend/src/lib/auth/crypto.ts`
- Test: `backend/src/lib/phone.test.ts`, `backend/src/lib/auth/crypto.test.ts`

**Interfaces:**
- Produces:
  ```ts
  export function normalizeEthiopianPhone(raw: string): string | null; // same rules as the app
  export const ETHIOPIAN_E164: RegExp;                                 // /^\+251[79]\d{8}$/
  export function generateOtp(): string;                               // 6 digits, leading zeros kept
  export function hashOtp(secret: string, phone: string, code: string): string; // hex HMAC-SHA256
  export function otpMatches(secret: string, phone: string, code: string, hash: string): boolean; // constant-time
  export function newRefreshToken(): string;                           // 43-char base64url (32 bytes)
  export function hashToken(token: string): string;                    // hex SHA-256
  ```

- [ ] **Step 1: Write the failing tests:**
  - `normalizeEthiopianPhone`:
    - `'0911223344'`, `'911223344'`, `'251911223344'`, `'+251 91 122 3344'` and `'0711223344'` all normalize to the E.164 form
    - `'0811223344'`, `'12345'` and `''` give `null`
  - `generateOtp()` matches `/^\d{6}$/` over 1000 calls, with at least one leading-zero code in 10,000 calls (proves zero-padding).
  - `otpMatches` is true for the right code and false for the wrong code, the wrong phone, or the wrong secret. `hashOtp` never contains the code.
  - `newRefreshToken()` gives 43 chars `[A-Za-z0-9_-]`, unique across 1000 calls. `hashToken` is deterministic and 64 hex characters.
- [ ] **Step 2:** Run `pnpm test src/lib/phone.test.ts src/lib/auth`. Expected: FAIL (modules missing).
- [ ] **Step 3:** Implement with `node:crypto` (`randomInt`, `createHmac`, `timingSafeEqual`, `randomBytes`, `createHash`).
- [ ] **Step 4:** Run the same command. Expected: PASS.
- [ ] **Step 5:** Commit `feat(backend): phone normalization and OTP/token crypto` and push.

---

### Task 3: JWT and the SMS sender

**Files:**
- Create: `backend/src/lib/auth/jwt.ts`, `backend/src/lib/sms.ts`
- Modify: `backend/src/app.ts` (`AppDeps` gains `sms` and `now`), `backend/test/helpers/app.ts`
- Test: `backend/src/lib/auth/jwt.test.ts`, `backend/src/lib/sms.test.ts`

**Interfaces:**
- Consumes: `Config`, `AppError`, `unauthorized`.
- Produces:
  ```ts
  export type TokenScope = 'full' | 'onboarding';
  export interface AccessClaims { userId: string; role: Role | null; tokenVersion: number; scope: TokenScope }
  export async function signAccessToken(secret: string, ttl: string, claims: AccessClaims, now: Date): Promise<string>;
  export async function verifyAccessToken(secret: string, token: string, now: Date): Promise<AccessClaims>;
  //   throws AppError 401 TOKEN_EXPIRED when expired, 401 UNAUTHORIZED for anything else
  export function ttlToMs(ttl: string): number; // '30d' | '15m' | '60s' | '12h' → ms; throws on bad input

  export interface SmsSender { readonly kind: 'mock' | 'sms'; sendOtp(phone: string, code: string): Promise<void> }
  export class MockSmsSender implements SmsSender {
    readonly kind: 'mock';
    constructor(log?: (msg: string) => void);
    lastCodeFor(phone: string): string | undefined; // for tests
  }
  // AppDeps additions: sms: SmsSender; now?: () => Date (default () => new Date())
  // buildTestApp returns { ..., sms: MockSmsSender, clock: { now(): Date; advance(ms: number): void } }
  ```
  - JWT claims: `sub`, `role` (null is allowed), `tv`, `scope`, `iat`, `exp`. Issuer `bookethio`, audience `bookethio-app`. jose's `currentDate` is set from `now`.

- [ ] **Step 1: Write the failing tests:**
  - **JWT:** sign then verify returns the same claims. A token signed at T with `'15m'` and verified at T+16m throws `TOKEN_EXPIRED`. A tampered token, the wrong secret, or the wrong audience throws `UNAUTHORIZED`. `ttlToMs('30d') === 2_592_000_000`; `ttlToMs('abc')` throws.
  - **SMS:** `MockSmsSender.sendOtp('+251911223344','123456')` calls `log` with a message containing `+2519*****344` and `123456`; `lastCodeFor` returns `'123456'`.
- [ ] **Step 2:** Run `pnpm test src/lib/auth/jwt.test.ts src/lib/sms.test.ts`. Expected: FAIL.
- [ ] **Step 3:** Implement. `pnpm add -E jose@6.3.0`. Wire `sms` and `now` into `AppDeps`:
  - `server.ts` builds `new MockSmsSender((m) => app.log.info(m))` when `config.smsProvider === 'mock'`.
  - `buildTestApp` defaults to a fresh `MockSmsSender` and a controllable clock starting at `2026-12-08T09:00:00Z`.
- [ ] **Step 4:** Run `pnpm test`. Expected: PASS.
- [ ] **Step 5:** Commit `feat(backend): JWT signing and mock SMS sender` and push.

---

### Task 4: `POST /auth/otp/send`

**Files:**
- Create: `backend/src/modules/auth/schemas.ts`, `backend/src/modules/auth/service.ts`, `backend/src/modules/auth/routes.ts`
- Modify: `backend/src/app.ts` (register `authRoutes`)
- Test: `backend/src/modules/auth/otp-send.test.ts`

**Interfaces:**
- Consumes: `normalizeEthiopianPhone`, `generateOtp`, `hashOtp`, `SmsSender`, `now`, `otpCodes`.
- Produces:
  - `POST /auth/otp/send` with body `{ phone: string }` returns 200 `{ delivery: 'mock' | 'sms', expiresInSeconds: 300, resendInSeconds: 30 }`.
  - `export function authRoutes(app: FastifyInstance, deps: AppDeps): void`
  - `export class AuthService { constructor(deps: AppDeps); sendOtp(phone: string): Promise<{ delivery: 'mock'|'sms' }> }`

- [ ] **Step 1: Write the failing tests** (each test calls `resetDb` first):
  - Sending to `'+251911223344'` gives 200 `{ delivery: 'mock', expiresInSeconds: 300, resendInSeconds: 30 }`. `sms.lastCodeFor('+251911223344')` matches `/^\d{6}$/`. The `otp_codes` row's `code_hash` isn't the code, and `expires_at` = clock + 5 min.
  - Sending `'0911223344'` stores the phone as `'+251911223344'` (review focus #5).
  - `'+251811223344'` gives 400 `VALIDATION_ERROR` with `details.phone`.
  - A second send 10 s later gives 429 `OTP_COOLDOWN` with `details.retryAfterSeconds === 20`. The same thing sent as `'0911223344'` is also on cooldown (review focus #5). After `clock.advance(30_000)`, sending again gives 200.
  - Six sends spaced 31 s apart: the 6th gives 429 `OTP_RATE_LIMITED`. After advancing 1 hour, it works again.
  - A new code replaces the old one: after send A, wait 31 s, send B, verifying with code A gives `OTP_INVALID`. (Written here, passes in Task 5.)
- [ ] **Step 2:** Run `pnpm test src/modules/auth/otp-send.test.ts`. Expected: FAIL (404 `NOT_FOUND`).
- [ ] **Step 3:** Implement:
  - In one transaction: lock the phone with `pg_advisory_xact_lock(hashtext(phone))`, check the cooldown and the hourly count from `otp_codes.created_at` compared against `now()`, mark earlier unconsumed codes consumed, and insert the new row.
  - Send the SMS after commit.
  - Route rate limit `{ max: 30, timeWindow: '1 minute' }`.
- [ ] **Step 4:** Run `pnpm test src/modules/auth`. Expected: PASS, apart from the "new code replaces old" test, which needs verify.
- [ ] **Step 5:** Commit `feat(backend): send OTP with cooldown and hourly limits` and push.

---

### Task 5: `POST /auth/otp/verify`

**Files:**
- Modify: `backend/src/modules/auth/{schemas,service,routes}.ts`
- Create: `backend/test/contract/auth.contract.ts`
- Test: `backend/src/modules/auth/otp-verify.test.ts`

**Interfaces:**
- Consumes: `otpMatches`, `signAccessToken`, `newRefreshToken`, `hashToken`, `users`, `refreshTokens`.
- Produces:
  - `POST /auth/otp/verify` with body `{ phone, code }` (code `/^\d{6}$/`) returns 200 `AuthResponse`.
  - `export const authResponseContract: z.ZodType`: mirrors `AuthSession.fromApi`. `user.id`, `phone` and `role` are non-null strings, `name` and `photoUrl` are string or null, `isNewUser` is boolean, and `tokens.accessToken` and `refreshToken` are strings.
  - `AuthService.issueSession(user: User, opts?: { familyId?: string }): Promise<AuthResponse>`, used by Tasks 6 and 7.

- [ ] **Step 1: Write the failing tests:**
  - **New phone:** send, then verify with the right code, gives 200. The body passes `authResponseContract`, with `user.isNewUser === true`, `user.role === 'CUSTOMER'`, `user.name === null`. A `users` row exists with `role = null`. The access token's scope is `onboarding`.
  - **Existing user with role `PROVIDER`:** verify gives `isNewUser === false`, `role === 'PROVIDER'`, scope `full`.
  - **Error codes:**
    - wrong code gives 400 `OTP_INVALID` and `attempts` becomes 1
    - after 5 wrong codes, the right code gives 400 `OTP_MAX_ATTEMPTS`
    - `clock.advance(5 * 60_000 + 1)` then the right code gives 400 `OTP_EXPIRED`
    - a phone that never asked gives 400 `OTP_NONE`
    - a code that was already used gives 400 `OTP_NONE`
  - **A disabled user** (`is_active = false`) with the right code gets 403 `ACCOUNT_DISABLED`.
  - **Concurrency (review focus #1):** `Promise.all` of two verifies with the right code gives exactly one 200 and one 400 `OTP_NONE`.
  - **Concurrency (review focus #2):** `Promise.all` of 10 wrong-code verifies, then the right code, gives `OTP_MAX_ATTEMPTS`, and `attempts` never exceeds 10 increments while only 5 can count.
- [ ] **Step 2:** Run `pnpm test src/modules/auth/otp-verify.test.ts`. Expected: FAIL (404).
- [ ] **Step 3:** Implement:
  1. Find the latest unconsumed code for the phone.
  2. Check expiry.
  3. Count the attempt atomically: `UPDATE otp_codes SET attempts = attempts + 1 WHERE id = $1 AND attempts < 5 RETURNING attempts`. No row back means `OTP_MAX_ATTEMPTS`.
  4. Compare the code. On a match, consume it atomically: `UPDATE … SET consumed_at = now() WHERE id = $1 AND consumed_at IS NULL RETURNING id`. No row back means `OTP_NONE`.
  5. Upsert the user, then `issueSession`.
- [ ] **Step 4:** Run `pnpm test src/modules/auth`. Expected: PASS, including Task 4's "new code replaces old".
- [ ] **Step 5:** Commit `feat(backend): verify OTP and issue sessions` and push.

---

### Task 6: Auth guard and `POST /auth/complete-profile`

**Files:**
- Create: `backend/src/lib/auth/guard.ts`
- Modify: `backend/src/modules/auth/{schemas,service,routes}.ts`
- Test: `backend/src/lib/auth/guard.test.ts`, `backend/src/modules/auth/complete-profile.test.ts`

**Interfaces:**
- Produces:
  ```ts
  export interface AuthContext { user: User; scope: TokenScope }
  declare module 'fastify' { interface FastifyRequest { auth: AuthContext | null } }
  export function requireAuth(deps: AppDeps, opts?: { roles?: Role[]; allowOnboarding?: boolean }): preHandlerAsyncHookHandler;
  ```
  - `POST /auth/complete-profile` with body `{ phone, accountType: 'CUSTOMER'|'PROVIDER'|'ADMIN', name: string (trimmed, 2–60 chars), photoUrl?: string|null (≤500) }` returns 200 `AuthResponse`. It requires auth with `allowOnboarding: true`.

- [ ] **Step 1: Write the failing guard tests.** Register test routes for these cases: `requireAuth` default, `{ roles: ['ADMIN'] }`, and `{ allowOnboarding: true }`.
  - no header → 401 `UNAUTHORIZED`
  - `Bearer garbage` → 401 `UNAUTHORIZED`
  - expired token → 401 `TOKEN_EXPIRED`
  - user's `token_version` bumped after issue → 401 `TOKEN_REVOKED` (review focus #4)
  - user disabled after issue → 403 `ACCOUNT_DISABLED` (review focus #4)
  - onboarding token on a default route → 403 `PROFILE_INCOMPLETE`
  - `CUSTOMER` on an admin route → 403 `FORBIDDEN`
  - a valid token sets `request.auth.user.id`
- [ ] **Step 2: Write the failing complete-profile tests:**
  - **New user (onboarding token):**
    - `{ phone, accountType: 'PROVIDER', name: '  Abebe Kebede ', photoUrl: 'mock://photo.jpg' }` gives 200 with `role 'PROVIDER'`, `name 'Abebe Kebede'`, `photoUrl 'mock://photo.jpg'`, `isNewUser false`, and a new access token with scope `full`. The old refresh token's family is revoked.
    - `accountType: 'ADMIN'` gives 403 `ROLE_NOT_ALLOWED`.
  - **Phone different from the token's user:** 403 `PHONE_MISMATCH`.
  - **Returning users:**
    - `CUSTOMER` requesting `PROVIDER` → role `PROVIDER`
    - `PROVIDER` requesting `CUSTOMER` → role stays `PROVIDER` (review focus #3)
    - `ADMIN` requesting `CUSTOMER` → role stays `ADMIN` (review focus #3)
  - **Name:** 1 character or 61 characters gives 400 `VALIDATION_ERROR` with `details.name`.
  - **No token:** 401 `UNAUTHORIZED`.
- [ ] **Step 3:** Run `pnpm test src/lib/auth/guard.test.ts src/modules/auth/complete-profile.test.ts`. Expected: FAIL.
- [ ] **Step 4:** Implement `requireAuth`:
  1. Parse `Authorization: Bearer`.
  2. `verifyAccessToken`.
  3. Load the user by ID. Missing user → `UNAUTHORIZED`.
  4. `!isActive` → `ACCOUNT_DISABLED`; `tv !== tokenVersion` → `TOKEN_REVOKED`; scope or role checks as above.

  Then the role rules from Global Constraints in `AuthService.completeProfile`, and run `issueSession` in a new family after revoking the user's onboarding families.
- [ ] **Step 5:** Run `pnpm test`. Expected: PASS.
- [ ] **Step 6:** Commit `feat(backend): auth guard and complete-profile with server-owned roles` and push.

---

### Task 7: `POST /auth/refresh` and `POST /auth/logout`

**Files:**
- Modify: `backend/src/modules/auth/{schemas,service,routes}.ts`
- Test: `backend/src/modules/auth/refresh-logout.test.ts`

**Interfaces:**
- Produces:
  - `POST /auth/refresh` with body `{ refreshToken }` returns 200 `AuthResponse` (same family, new refresh token).
  - `POST /auth/logout` with body `{ refreshToken }` returns 204, always (idempotent, never says whether the token existed).

- [ ] **Step 1: Write the failing tests:**
  - **Refresh** with a valid token gives 200 and a new pair. The old token is now `revoked_at` set, with `replaced_by` = the new ID.
  - **Reuse:** refreshing again with the *old* token gives 401 `REFRESH_REUSED`. The whole family is revoked, so the new token also gives 401 `REFRESH_REUSED`.
  - **Bad tokens:** an unknown token gives 401 `REFRESH_INVALID`. After `clock.advance(60 days + 1 ms)` the token gives 401 `REFRESH_EXPIRED`. A disabled user gives 403 `ACCOUNT_DISABLED`.
  - **Onboarding user:** refresh keeps scope `onboarding` and `isNewUser true`.
  - **Logout:** gives 204, then refresh with that token gives 401 `REFRESH_REUSED`. Logout with an unknown token also gives 204.
- [ ] **Step 2:** Run `pnpm test src/modules/auth/refresh-logout.test.ts`. Expected: FAIL.
- [ ] **Step 3:** Implement. In a transaction: `SELECT … FOR UPDATE` on the token row, then classify it as invalid, reused (revoked), expired or valid, then rotate. Logout sets `revoked_at` on the token's whole family.
- [ ] **Step 4:** Run `pnpm test`. Expected: PASS.
- [ ] **Step 5:** Commit `feat(backend): refresh token rotation with reuse detection, and logout` and push.

---

### Task 8: Create-admin command, docs, progress, merge

**Files:**
- Create: `backend/src/cli/create-admin.ts`
- Modify: `backend/package.json` (script `admin:create`), `backend/README.md`, `README.md`, `docs/ROADMAP.md`
- Test: `backend/src/cli/create-admin.test.ts`

**Interfaces:**
- Produces:
  ```ts
  export async function createAdmin(db: Db, input: { phone: string; name: string }): Promise<{ user: User; created: boolean }>;
  ```
  - The `pnpm admin:create --phone 0911223344 --name "Yohannes"` script normalizes the phone, creates or promotes the user to `ADMIN`, bumps `token_version` (so old tokens carry the new role), and prints `Admin ready: +2519*****344 (created|promoted)`.
  - Exit 1 with a usage line on a bad or missing phone or name.

- [ ] **Step 1: Write the failing tests:**
  - **New phone:** `created: true`, role `ADMIN`.
  - **Existing `CUSTOMER`:** `created: false`, role `ADMIN`, `tokenVersion` incremented.
  - **Bad phone:** throws `AppError` with code `VALIDATION_ERROR`.
- [ ] **Step 2:** Run `pnpm test src/cli`. Expected: FAIL. Then implement, then PASS. Add the script `"admin:create": "tsx src/cli/create-admin.ts"`. In Docker it's `node dist/cli/create-admin.js`.
- [ ] **Step 3: Manual end-to-end with curl** against `pnpm dev` (database from `docker compose up -d db`):
  1. send to `0911223344` and read the code from the dev log
  2. verify (`isNewUser: true`)
  3. complete-profile as `CUSTOMER`
  4. refresh
  5. logout

  Expected: each status as in the tests, and the logs show `+2519*****344`, never the full phone, except the mock SMS line.
- [ ] **Step 4:** Raise the coverage gate in `vitest.config.ts` with a per-path threshold `'src/modules/auth/**': { lines: 90, branches: 85, functions: 90, statements: 90 }` (spec §11). Run `pnpm test:coverage`. Expected: PASS.
- [ ] **Step 5:** Update the docs:
  - `backend/README.md`: an "Auth" section covering the flow, the error codes, and how to read the mock OTP in dev.
  - `README.md`: step 1 at `🟡 Piece 2/5 (login) done`, overall **15%**, plus a "Done so far" line.
  - `docs/ROADMAP.md` §2: mark "expired login isn't handled" as half done. The server side (refresh) is ready; the app side is step 2.
- [ ] **Step 6:** Commit `docs: auth docs and progress update` and push. Open a PR. Watch every check, GitGuardian included, until green. Then fast-forward `main` locally, run the full suite on `main`, and push `main`.
