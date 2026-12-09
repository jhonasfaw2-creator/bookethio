# Backend Piece 4b: Idempotency Keys for Bookings Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** if the app sends the same "book" request twice (a weak network, a double tap, an automatic retry), the customer gets their one booking back, not a second booking and not a false "slot taken".

**Architecture:**
- A new `idempotency_keys` table, and a helper `withIdempotency()` in `backend/src/lib/idempotency.ts`. Its key insert and the booking happen in **one transaction**.
- `POST /bookings` reads an optional `Idempotency-Key` header and runs through the helper.
- The app creates one random key per booking attempt and sends it with every retry of that attempt.
- Later, Chapa payments reuse the same helper.

**Tech Stack:** no new dependencies. Node's `crypto` gives the request hash; Dart's `Random.secure()` gives the app's key.

**Spec:** `docs/superpowers/specs/2026-12-08-backend-design.md` §8.4 (no double bookings) and §10 (reliability); `docs/ENGINEERING-PRINCIPLES.md` decision 3.

## References

Every decision below follows a checked source. Both main pages were read in full on 2026-12-09.

| Decision | Source | What it says |
|---|---|---|
| Client sends a unique key in an `Idempotency-Key` header on POST | [Stripe API docs](https://docs.stripe.com/api/idempotent_requests) | "all `POST` requests accept idempotency keys"; suggests "V4 UUIDs, or another random string with enough entropy" |
| Keys are unique **per user** `(user_id, key)` | [Brandur Leach, Stripe engineer: Implementing Stripe-like idempotency keys in Postgres](https://brandur.org/idempotency-keys) | A unique index "across `(user_id, idempotency_key)`" |
| Store the request's method, path, params and the response | brandur.org (above) | Table columns `request_method`, `request_path`, `request_params`, `response_code`, `response_body` |
| Same key with different parameters is refused with 409 | brandur.org: `error_params_mismatch` (409); Stripe: "errors if they're not the same" | Reusing a key with other parameters "is a bug" |
| Keys are forgotten after 24 hours | Stripe: "remove keys … after they're at least 24 hours old"; brandur.org: "say 24 hours or so" | |
| Key length is limited | brandur.org: 100 characters; Stripe: up to 255 | We take brandur's 100 |
| Concurrency is decided by PostgreSQL, not app code | brandur.org: a unique constraint plus a transaction, so "one of them will be aborted by Postgres" | |
| Why this matters for bookings and payments | [Airbnb: Avoiding Double Payments in a Distributed Payments System](https://medium.com/airbnb-engineering/avoiding-double-payments-in-a-distributed-payments-system-2981f6b070bb); [Stripe blog](https://stripe.com/blog/idempotency) | Retries on unreliable networks must not double-charge or double-book |

**Where we deliberately differ, and why:**

1. **Concurrency.**
   - In brandur.org, a second request that arrives while the first is still running gets 409 "in progress". The reason is that his API does multi-step work (calls to other services) with recovery points.
   - Our booking is **one database transaction**. When the same key is inserted twice, PostgreSQL makes the second insert wait until the first commits. The second request then finds the saved response and replays it.
   - So both taps get 201 with the same booking. That is better for the customer and has no "in progress" state to manage.
2. **Errors are not saved.**
   - Stripe saves results once execution has started, 500s included. brandur.org saves final non-recoverable results.
   - Because ours is one transaction, a failed request (`SLOT_TAKEN`, `SLOT_UNAVAILABLE`, …) **rolls back its key row too**. A retry runs fresh and gets a current answer.
   - This is safe because a failed booking created nothing. Payments may need to save errors later; that is decided in the payments piece.
3. **No recovery points.** brandur.org's `recovery_point` and `locked_at` exist for multi-step work that can stop halfway. One transaction can't stop halfway, so we leave them out.

## Global Constraints

- **Branch and commits:**
  - Branch `feat/backend-idempotency` from `main`.
  - Small Conventional Commits with lowercase subjects, authored by the owner, **no Co-Authored-By trailer**. Push after every commit.
  - PR, all checks green (GitGuardian included), then a local fast-forward into `main`, the full suite on `main`, and push.
- **Header:**
  - `Idempotency-Key`, optional, 1–100 characters from `[A-Za-z0-9_-]`. Anything else is 400 `VALIDATION_ERROR` with `details.idempotencyKey`.
  - No header means behaviour is exactly as today, so older app builds keep working.
- **Scope:** `(user_id, key)` is unique. Two users may use the same key without affecting each other.
- **Request fingerprint:**
  - `sha256` of `method + ' ' + path + '\n' + canonical JSON of the validated body`, with keys sorted.
  - The same key with a different fingerprint gives 409 `IDEMPOTENCY_KEY_REUSED`, message "This request key was already used for a different request."
- **Replay:**
  - Returns the saved status code and body exactly, plus the response header `Idempotent-Replayed: true`. (That header is our choice; neither source page specifies it.)
  - It creates no second booking and no second notification.
- **Expiry:** a key older than **24 hours** (by `deps.now`) is treated as unused. The old row is deleted and the request runs fresh. `pnpm db:prune-idempotency` deletes expired rows; it gets scheduled when we host (step 9).
- **Privacy:** never log the key or the body.

## Review Focus

1. **Double tap:** two identical requests in parallel give two 201 responses with the same booking `id`, exactly one booking row, and one provider notification. Test in Task 2.
2. **A retry after a failure:** the first try gets `SLOT_UNAVAILABLE`, then the provider opens that time, then a retry with the same key books successfully, because errors aren't saved. Test in Task 2.
3. **A key reused for another slot** (an app bug): 409 `IDEMPOTENCY_KEY_REUSED`, and the first booking is untouched. Test in Task 2.
4. **The same key from two different customers:** both get their own booking. Test in Task 2.
5. **A key reused after 24 hours:** runs as a new request. Test in Task 1.

## File map

```
backend/src/db/schema.ts                    # Task 1: + idempotency_keys
backend/drizzle/0006_idempotency_keys.sql   # Task 1 (generated)
backend/src/lib/idempotency.ts              # Task 1: withIdempotency, requestFingerprint, pruneIdempotencyKeys
backend/src/lib/idempotency.test.ts         # Task 1
backend/src/modules/bookings/routes-customer.ts   # Task 2
backend/src/modules/bookings/booking.service.ts   # Task 2: create() takes an optional executor
backend/src/modules/bookings/idempotent-booking.test.ts  # Task 2
backend/src/cli/prune-idempotency.ts        # Task 3
app/lib/services/api_client.dart            # Task 4: optional headers on post
app/lib/services/customer_api.dart          # Task 4: idempotencyKey
app/lib/screens/booking_confirmation_screen.dart  # Task 4: one key per attempt
```

---

### Task 1: Table and `withIdempotency()`

**Interfaces:**
- **Produces:**
  - Table `idempotencyKeys`: `id` uuid pk, `userId` FK users cascade, `key` text, `requestHash` text, `responseCode` smallint, `responseBody` jsonb, `createdAt`. Unique index `idempotency_keys_user_key_unique` on `(userId, key)`.
  - `requestFingerprint(method: string, path: string, body: unknown): string` returns sha256 hex over sorted-key JSON.
  - `withIdempotency<T>(db: Db, opts: { userId: string; key: string | undefined; fingerprint: string; now: Date }, work: (tx: Tx) => Promise<{ code: number; body: T }>): Promise<{ code: number; body: T; replayed: boolean }>`
    - No key: runs `work` in a plain transaction.
    - With a key, in one transaction:
      1. Delete this user's row for the key if it's older than 24 hours.
      2. `insert … on conflict do nothing returning id`.
      3. If nothing came back, select the row: a hash mismatch throws `IDEMPOTENCY_KEY_REUSED`; otherwise replay it.
      4. If inserted, run `work(tx)` and save the code and body.
  - `pruneIdempotencyKeys(db: Db, now: Date): Promise<number>`.

- [ ] **Step 1: Write the failing tests** (`idempotency.test.ts`, real DB; `work` is a counter that returns `{ code: 201, body: { n } }`):
  - **Fingerprint:** `{a:1,b:2}` and `{b:2,a:1}` give the same fingerprint; a different body or a different path gives a different one.
  - **No key:** `work` runs every time.
  - **Same key and fingerprint twice:** `work` runs once; the second call returns the same body with `replayed: true`.
  - **Two calls in parallel** (`Promise.all`): `work` runs once, both return the same body, one is `replayed`.
  - **Same key with a different fingerprint:** rejects with code `IDEMPOTENCY_KEY_REUSED`, status 409.
  - **Same key, different users:** `work` runs twice.
  - **`work` throws:** the error propagates, no row remains, and the next call with the same key runs `work`.
  - **Expiry:** the same key at `now + 24h + 1s` runs `work` again.
  - **Pruning:** `pruneIdempotencyKeys` deletes only rows older than 24 hours and returns the count.
- [ ] **Step 2:** Run `pnpm vitest run src/lib/idempotency.test.ts`. Expected: FAIL (module missing).
- [ ] **Step 3:** Add the table, run `pnpm db:generate --name idempotency_keys`, and implement the helper.
- [ ] **Step 4:** Run the same command, then `pnpm typecheck && pnpm lint`. Expected: PASS and clean.
- [ ] **Step 5: Commit:** `feat(db): add idempotency keys so retried requests are answered once`.

### Task 2: `POST /bookings` uses it

**Interfaces:**
- **Consumes:** `withIdempotency`, `requestFingerprint`.
- **Changes:**
  - `BookingService.create(customer, body, exec?: Tx)` runs on the given transaction when one is passed.
  - The route validates the header with a Zod `headers` schema: `{ 'idempotency-key': z.string().regex(/^[A-Za-z0-9_-]{1,100}$/).optional() }`.
  - The `VALIDATION_ERROR` details key must be `idempotencyKey`. Map it in the route schema or the error handler, whichever keeps other routes unchanged; a test proves it.
  - The route sets `Idempotent-Replayed: true` on replays.

- [ ] **Step 1: Write the failing tests** (`idempotent-booking.test.ts`):
  - **Retry:** the same key and body sent twice gives 201 both times, the same `id` and `reference`, the second with the `idempotent-replayed: true` header, one booking row and one `BOOKING_REQUESTED` notification.
  - **In parallel:** two simultaneous sends both return 201 with the same `id`, and there is one row.
  - **After a failure:** a key that first got 409 `SLOT_UNAVAILABLE` (paused business), then is retried after un-pausing, gets 201.
  - **Reused for another slot:** the same key with a different `scheduledAt` gives 409 `IDEMPOTENCY_KEY_REUSED`, and the first booking is unchanged.
  - **Two customers, same key:** each gets their own booking.
  - **Bad key:** `'has space'` or 101 characters gives 400 with `details.idempotencyKey`.
  - **No header:** the existing behaviour, where a second identical request gives `SLOT_TAKEN`.
- [ ] **Step 2:** Run `pnpm vitest run src/modules/bookings`. Expected: the new tests FAIL and the old ones pass.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the same command. Expected: PASS.
- [ ] **Step 5: Commit:** `feat(bookings): answer a retried booking request with the original booking`.

### Task 3: Prune command

- [ ] **Step 1: Write the failing test.** Extend `idempotency.test.ts` with the CLI-level function `runPrune(db, now)`; it logs only the count.
- [ ] **Step 2: Implement.**
  - `src/cli/prune-idempotency.ts`, following the structure of `seed-demo.ts`.
  - Add the script `"db:prune-idempotency"` to `package.json`.
  - Document it in `backend/README.md`, under Scripts, as "run daily once hosted".
- [ ] **Step 3: Check.** Run `pnpm vitest run src/lib/idempotency.test.ts`. Expected: PASS.
- [ ] **Step 4: Commit:** `feat(cli): add a command that forgets expired request keys`.

### Task 4: The app sends a key

**Interfaces:**
- `ApiClient.post(path, {body, headers})`, where `headers` are merged over the defaults.
- `CustomerApi.createBooking(..., {String? idempotencyKey})` sends `Idempotency-Key` when it's set.
- `newIdempotencyKey()` in `app/lib/services/idempotency_key.dart` returns 32 hex characters from `Random.secure()`.
- The booking confirmation screen creates **one key per attempt**:
  - a field set when the screen opens,
  - reused when the user taps "retry" after a network error,
  - replaced after a definite answer (success, `SLOT_TAKEN`, `SLOT_UNAVAILABLE`).

- [ ] **Step 1: Write the failing test.** `app/test/idempotency_key_test.dart`: the key is 32 hex characters, and 100 keys are all different.
- [ ] **Step 2:** Run `flutter test test/idempotency_key_test.dart`. Expected: FAIL.
- [ ] **Step 3:** Implement the three app changes.
- [ ] **Step 4:** Run `flutter analyze && flutter test`. Expected: no issues, and all tests pass.
- [ ] **Step 5: Commit:** `feat(app): send one request key per booking attempt`.

### Task 5: Docs, merge

- [ ] **Step 1: Update the docs.**
  - `docs/ENGINEERING-PRINCIPLES.md`: decision 3 becomes ✅ done, with the file paths.
  - `backend/README.md`: an "Idempotency-Key" section.
  - Root `README.md`: a progress-log entry.
- [ ] **Step 2:** Run `pnpm typecheck && pnpm lint && pnpm test --coverage`. Expected: green, at or above the thresholds.
- [ ] **Step 3: Commit:** `docs: record idempotency keys`. Then the PR, the checks, a whole-branch self-review, the fast-forward merge, the suite on `main`, and push.
