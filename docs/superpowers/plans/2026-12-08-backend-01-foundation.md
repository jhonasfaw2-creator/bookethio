# Backend Piece 1: Foundation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** An empty but production-grade API server in `backend/`. It has the full engineering toolchain, a database connection with migrations, the app's error format, health checks, Docker, and CI, so every later piece only adds features.

**Architecture:** `buildApp(deps)` builds a Fastify instance, used by both `server.ts` and the tests. Config is validated with Zod at startup. Drizzle talks to PostgreSQL through the `postgres` driver. Tests run against a real PostgreSQL 18 started by Testcontainers. Every error leaves the server as `{ error, code, details? }`.

**Tech Stack:**
- Node 26, pnpm, TypeScript 6.0.3 (strict)
- Fastify 5.12, fastify-type-provider-zod 7, Zod 4.6
- Drizzle ORM 0.45 + drizzle-kit 0.31, postgres 4.2
- Vitest 5.1, @testcontainers/postgresql 12
- ESLint 10 + typescript-eslint 8.75, Prettier 3.10
- Husky 9, lint-staged 17, commitlint 21, gitleaks
- GitHub Actions, Docker

**Spec:** `docs/superpowers/specs/2026-12-08-backend-design.md` (sections 4, 5, 6, 10, 12)

**Deliberately deferred from spec §5:** the Sentry hookup moves to step 9 (hosting), because it needs an account and a DSN. `SENTRY_DSN` is already accepted by config (Task 3), so adding it later changes no interfaces.

This is plan 1 of 5 for step 1. The later plans are auth, then categories and providers, then availability and bookings, then admin, followed by the end-to-end check. Each is written when the previous one is merged.

## Global Constraints

- The git root is `~/bookethio`. The backend lives in `backend/`, the Flutter app in `app/` (don't touch it).
- Commits are authored by `jhonasfaw2-creator <250324038+jhonasfaw2-creator@users.noreply.github.com>` (already the repo's local config). **No `Co-Authored-By` trailer.** Conventional Commit messages. Push after every commit.
- Work on branch `feat/backend-foundation`. Open a PR at the end and merge into `main` once CI is green.
- Node `26` (`.nvmrc`). `"type": "module"`, ESM only. Pin exact versions (no `^`).
- TypeScript `6.0.3`. `typescript-eslint` 8.75 requires `<6.1.0`, so **not** TS 7.
- Error body is always `{ "error": string, "code": string, "details"?: object }`. Validation failures use HTTP 400, `code: "VALIDATION_ERROR"`, `error: "Validation failed"`, and `details` as a flat map from field path to message, e.g. `{ "phone": "Required" }`.
- Default port `3000`, host `0.0.0.0`. The app calls `http://10.0.2.2:3000` from the emulator and the LAN IP from phones.
- Never log the `authorization` header, `refreshToken`, `code` (OTP) or full phone numbers.
- No secrets in git: `.env` is ignored, and `.env.example` is committed with placeholders.

## Review Focus

1. **Malformed JSON body** (`{"phone":`) gets a 400 `VALIDATION_ERROR` in the error shape, not a 500 or Fastify's default body. Test in Task 4.
2. **Unknown route or wrong method** gets a 404 `{ error: "Not found", code: "NOT_FOUND" }`; the app's `ApiClient` shows `error` to the user. Test in Task 4.
3. **Oversized body** (over 1 MiB) gets a 413 `PAYLOAD_TOO_LARGE` in the error shape. Test in Task 4.
4. **Database down while running:** `/health/ready` returns 503 `DB_UNAVAILABLE` quickly (under 3 s), and `/health` still returns 200. Test in Task 5.
5. **Missing or bad env vars at startup:** the process exits with code 1 and one readable message listing every bad variable, with no stack trace. Test in Task 3.

## File map

```
.husky/pre-commit, .husky/commit-msg      # Task 2
package.json (root: hooks only)            # Task 2
commitlint.config.js, .gitleaks.toml       # Task 2
.github/workflows/ci.yml, codeql.yml       # Task 7
.github/dependabot.yml                     # Task 7
backend/
  package.json, pnpm-lock.yaml, tsconfig.json, tsconfig.build.json
  .nvmrc, .editorconfig, .prettierrc.json, eslint.config.js, vitest.config.ts
  .env.example, .dockerignore, Dockerfile, docker-compose.yml   # Task 6
  drizzle.config.ts                                              # Task 5
  drizzle/0000_extensions.sql (generated + edited)               # Task 5
  src/config.ts                          # Task 3: env validation
  src/lib/errors.ts                      # Task 4: AppError + helpers
  src/lib/error-handler.ts               # Task 4: maps everything to the error shape
  src/lib/logger.ts                      # Task 4: pino options + redaction
  src/app.ts                             # Task 4: buildApp()
  src/db/client.ts, src/db/schema.ts     # Task 5
  src/modules/health/routes.ts           # Task 5
  src/server.ts                          # Task 6: listen + graceful shutdown
  test/global-setup.ts                   # Task 5: Testcontainers Postgres
  test/helpers/app.ts                    # Task 5: buildTestApp()
docs/adr/0001-0003                       # Task 8
```

---

### Task 1: Backend package and toolchain

**Files:**
- Create: `backend/package.json`, `backend/tsconfig.json`, `backend/tsconfig.build.json`, `backend/.nvmrc`, `backend/.editorconfig`, `backend/.prettierrc.json`, `backend/eslint.config.js`, `backend/vitest.config.ts`, `backend/.gitignore`
- Test: `backend/src/smoke.test.ts` (deleted in Task 4)

**Interfaces:**
- Produces these scripts, which every later task and CI use:
  - `pnpm dev` runs `tsx watch src/server.ts`
  - `pnpm build` runs `tsc -p tsconfig.build.json`
  - `pnpm start` runs `node dist/server.js`
  - `pnpm lint` runs `eslint .`
  - `pnpm format` runs `prettier --write .` and `pnpm format:check` runs `prettier --check .`
  - `pnpm typecheck` runs `tsc --noEmit`
  - `pnpm test` runs `vitest run` and `pnpm test:coverage` runs `vitest run --coverage`
  - `pnpm db:generate` runs `drizzle-kit generate` and `pnpm db:migrate` runs `tsx src/db/migrate.ts`

- [ ] **Step 1:** `git switch -c feat/backend-foundation`, then `mkdir backend && cd backend && pnpm init`. Set `"type": "module"`, `"private": true`, `"engines": { "node": ">=26" }`, `"packageManager": "pnpm@12.23.0"`. Add the scripts above. Write `.nvmrc` containing `26`.
- [ ] **Step 2:** Install the exact dev dependencies:
  ```
  pnpm add -E -D typescript@6.0.3 @types/node@26.6.11 tsx@4.23.15 vitest@5.1.2 @vitest/coverage-v8@5.1.2 eslint@10.16.0 typescript-eslint@8.75.0 prettier@3.10.2
  ```
- [ ] **Step 3:** Write `tsconfig.json`:
  - `target: "ES2024"`, `module`/`moduleResolution: "NodeNext"`
  - `strict`, `noUncheckedIndexedAccess`, `exactOptionalPropertyTypes`, `noImplicitOverride`, `verbatimModuleSyntax`
  - `outDir: "dist"`, `rootDir: "."`, includes `src`, `test` and the config files

  `tsconfig.build.json` extends it, includes only `src`, excludes `**/*.test.ts`, and sets `rootDir: "src"`.
- [ ] **Step 4:** Set up formatting and linting:
  - `eslint.config.js`: `tseslint.configs.strictTypeChecked` + `stylisticTypeChecked` with `parserOptions.projectService: true`. Ignore `dist`, `coverage`, `drizzle`.
  - `.prettierrc.json`: `{ "singleQuote": true, "trailingComma": "all", "printWidth": 100 }`
  - `.editorconfig`: 2 spaces, LF, final newline.
- [ ] **Step 5:** Write `vitest.config.ts`:
  - `environment: 'node'`, `include: ['src/**/*.test.ts', 'test/**/*.test.ts']`
  - coverage `provider: 'v8'`, `include: ['src/**']`, `exclude: ['src/server.ts', 'src/db/migrate.ts']`
  - thresholds `{ lines: 85, functions: 85, branches: 80, statements: 85 }`
- [ ] **Step 6:** Write the smoke test `src/smoke.test.ts`: `expect(1 + 1).toBe(2)`.
- [ ] **Step 7:** Run `pnpm lint && pnpm typecheck && pnpm test && pnpm format:check`. Expected: all exit 0, and 1 test passes.
- [ ] **Step 8:** Commit `chore(backend): scaffold TypeScript toolchain` and push with `git push -u origin feat/backend-foundation`.

---

### Task 2: Repo git hooks (format, lint, commit message, secrets)

**Files:**
- Create: `package.json` (repo root), `.husky/pre-commit`, `.husky/commit-msg`, `commitlint.config.js`, `.gitleaks.toml`
- Modify: root `.gitignore` (add `node_modules/` at root; it's already listed)

**Interfaces:**
- Produces:
  - every commit is formatted and linted via lint-staged
  - commit messages must be Conventional Commits
  - gitleaks blocks staged secrets

- [ ] **Step 1:** Write a root `package.json` with `"private": true`, `"packageManager": "pnpm@12.23.0"` and the script `"prepare": "husky"`. Then:
  ```
  pnpm add -E -D husky@9.1.7 lint-staged@17.7.0 @commitlint/cli@21.3.0 @commitlint/config-conventional@21.3.0
  ```
  Then run `pnpm exec husky init`.
- [ ] **Step 2:** Set up commitlint. `commitlint.config.js` is `export default { extends: ['@commitlint/config-conventional'] }`, and `.husky/commit-msg` runs `pnpm exec commitlint --edit "$1"`.
- [ ] **Step 3:** Root `lint-staged` config in `package.json`:
  ```json
  { "backend/**/*.ts": ["pnpm --dir backend exec eslint --fix", "pnpm --dir backend exec prettier --write"],
    "backend/**/*.{json,md,yml,yaml}": "pnpm --dir backend exec prettier --write" }
  ```
- [ ] **Step 4:** `.husky/pre-commit` runs `pnpm exec lint-staged` and then `gitleaks git --staged --redact --no-banner`, but only when `command -v gitleaks` succeeds. If gitleaks is missing, print `gitleaks not installed: skipping local secret scan (CI still runs it)`. Install it locally with `sudo pacman -S gitleaks`.
- [ ] **Step 5:** Test that bad commit messages are rejected. Run `echo "added stuff" | pnpm exec commitlint`; it must exit non-zero with `subject may not be empty` or `type may not be empty`. Then run `echo "chore: test" | pnpm exec commitlint`; it must exit 0.
- [ ] **Step 6:** Test that secrets are blocked:
  - Create `backend/leak.txt` containing the fake key `AKIAIOSFODNN7EXAMPLEX` plus 40 random base64 characters as `aws_secret_access_key=`, and stage it.
  - Run `.husky/pre-commit`. It must exit non-zero with `leaks found`.
  - Unstage and delete the file.
- [ ] **Step 7:** Commit `chore: add commit hooks for lint, format, commit messages and secrets` and push.

---

### Task 3: Validated config

**Files:**
- Create: `backend/src/config.ts`
- Test: `backend/src/config.test.ts`

**Interfaces:**
- Produces:
  ```ts
  export type Config = {
    nodeEnv: 'development' | 'test' | 'production';
    port: number;              // PORT, default 3000
    host: string;              // HOST, default '0.0.0.0'
    databaseUrl: string;       // DATABASE_URL, required, postgres:// or postgresql://
    jwtSecret: string;         // JWT_SECRET, required, min 32 chars
    accessTokenTtl: string;    // ACCESS_TOKEN_TTL, default '30d' (spec §7)
    refreshTokenTtl: string;   // REFRESH_TOKEN_TTL, default '60d'
    smsProvider: 'mock';       // SMS_PROVIDER, default 'mock' (only value for now)
    logLevel: 'fatal'|'error'|'warn'|'info'|'debug'|'trace'|'silent'; // LOG_LEVEL, default 'info'
    corsOrigins: string[];     // CORS_ORIGINS, comma-separated, default []
    sentryDsn: string | undefined; // SENTRY_DSN, optional, unused until enabled
  };
  export class ConfigError extends Error { readonly issues: string[] }
  export function loadConfig(env: Record<string, string | undefined>): Config;
  ```

- [ ] **Step 1: Write the failing tests** in `config.test.ts`, with a `valid` env fixture (`DATABASE_URL=postgres://u:p@localhost:5432/db`, `JWT_SECRET` of 32 `x`s):
  - `loadConfig(valid)` gives `port 3000`, `host '0.0.0.0'`, `accessTokenTtl '30d'`, `smsProvider 'mock'`, `nodeEnv 'development'`, `corsOrigins []`.
  - `PORT='8080'` gives `port === 8080`. `PORT='abc'` throws `ConfigError` whose `issues` contains a string starting with `PORT:`.
  - With no `DATABASE_URL` and `JWT_SECRET='short'`, it throws `ConfigError` with `issues.length === 2` (all problems at once, review focus #5).
  - `NODE_ENV='production'` with `SMS_PROVIDER='mock'` throws `ConfigError` with an issue containing `mock SMS is not allowed in production` (spec §7).
  - `CORS_ORIGINS='https://a.et, https://b.et'` gives `['https://a.et','https://b.et']`.
- [ ] **Step 2:** Run `pnpm test src/config.test.ts`. Expected: FAIL, with `Cannot find module './config.js'`.
- [ ] **Step 3:** Implement `loadConfig` with a Zod object schema and `z.coerce.number().int().min(1).max(65535)` for `PORT`. Add the production + mock rule as `.superRefine`. Map Zod issues to `"<VAR>: <message>"` strings.
- [ ] **Step 4:** Run `pnpm test src/config.test.ts`. Expected: PASS (5 tests).
- [ ] **Step 5:** Commit `feat(backend): validate environment config at startup` and push.

---

### Task 4: App skeleton, error format, logging

**Files:**
- Create: `backend/src/lib/errors.ts`, `backend/src/lib/error-handler.ts`, `backend/src/lib/logger.ts`, `backend/src/app.ts`
- Delete: `backend/src/smoke.test.ts`
- Test: `backend/src/lib/error-handler.test.ts`, `backend/src/lib/logger.test.ts`

**Interfaces:**
- Consumes: `Config` (Task 3).
- Produces:
  ```ts
  // errors.ts
  export class AppError extends Error {
    constructor(statusCode: number, code: string, message: string, details?: Record<string, unknown>);
    readonly statusCode: number; readonly code: string; readonly details?: Record<string, unknown>;
  }
  export const badRequest: (code: string, message: string, details?: Record<string, unknown>) => AppError; // 400
  export const unauthorized: (code?: string, message?: string) => AppError; // 401, default 'UNAUTHORIZED','Sign in required'
  export const forbidden: (code?: string, message?: string) => AppError;    // 403, default 'FORBIDDEN','Not allowed'
  export const notFound: (message?: string) => AppError;                    // 404 'NOT_FOUND', default 'Not found'
  export const conflict: (code: string, message: string, details?: Record<string, unknown>) => AppError; // 409
  // app.ts
  export type AppDeps = { config: Config; db: Db };  // Db from Task 5; until then `db?: unknown`
  export async function buildApp(deps: AppDeps): Promise<FastifyInstance>;
  // logger.ts
  export function loggerOptions(config: Config): FastifyServerOptions['logger'];
  export function maskPhone(phone: string): string; // '+251911223344' -> '+2519*****344'
  ```

- [ ] **Step 1:** Install the runtime dependencies:
  ```
  pnpm add -E fastify@5.12.8 fastify-type-provider-zod@7.0.0 zod@4.6.7 @fastify/helmet@13.2.1 @fastify/cors@11.4.3 @fastify/compress@9.3.1 @fastify/rate-limit@11.3.0
  pnpm add -E -D pino-pretty@13.2.0
  ```
- [ ] **Step 2: Write the failing tests** in `error-handler.test.ts`. Build the app with `buildApp({ config: testConfig })` and register three throwaway routes in the test before `ready()`:
  - `POST /t/body` with a Zod body `{ phone: z.string() }`
  - `GET /t/app-error`, which throws `conflict('SLOT_TAKEN','That time was just booked', { slot: 'x' })`
  - `GET /t/crash`, which throws `new Error('db password is hunter2')`

  Then assert:
  - `POST /t/body` with `{}` gives 400 and the body equals `{ error: 'Validation failed', code: 'VALIDATION_ERROR', details: { phone: expect.any(String) } }`.
  - `POST /t/body` with the raw payload `{"phone":` and the JSON content type gives 400 with `code: 'VALIDATION_ERROR'` (review focus #1).
  - `GET /t/app-error` gives 409, `{ error: 'That time was just booked', code: 'SLOT_TAKEN', details: { slot: 'x' } }`.
  - `GET /t/crash` gives 500, `{ error: 'Something went wrong', code: 'INTERNAL_ERROR' }`, and the body text does not contain `hunter2`.
  - `GET /nope` and `DELETE /t/app-error` give 404, `{ error: 'Not found', code: 'NOT_FOUND' }` (review focus #2).
  - `POST /t/body` with a 2 MiB string gives 413 `code: 'PAYLOAD_TOO_LARGE'` (review focus #3).
  - Every response has an `x-request-id` header.
  - Rate limiting: with the app built with `rateLimitMax: 3`, the 4th `GET /t/app-error` within a minute gives 429 `code: 'RATE_LIMITED'`.
- [ ] **Step 3:** Write the failing tests in `logger.test.ts`:
  - `maskPhone('+251911223344') === '+2519*****344'`
  - Logging `{ req: { headers: { authorization: 'Bearer abc' } }, body: { code: '123456', refreshToken: 'r' } }` through a pino instance built from `loggerOptions` (with a stream that captures output) shows none of `abc`, `123456` or `r"` in the captured output. They appear as `[REDACTED]`.
- [ ] **Step 4:** Run `pnpm test src/lib`. Expected: FAIL, with modules not found.
- [ ] **Step 5:** Implement `buildApp`:
  - Fastify with `bodyLimit: 1_048_576`, `genReqId` using `crypto.randomUUID()`, `requestIdHeader: 'x-request-id'`, `logger: loggerOptions(config)`.
  - Zod type provider: `validatorCompiler`/`serializerCompiler`.
  - Register helmet; cors (`origin: config.corsOrigins.length ? config.corsOrigins : false`); compress; rate-limit (global `max: deps.rateLimitMax ?? 100`, `timeWindow: '1 minute'`, an `errorResponseBuilder` that returns the error shape with `RATE_LIMITED`).
  - `setErrorHandler`, `setNotFoundHandler`, and an `onSend` hook that echoes `x-request-id`.
  - Add `rateLimitMax?: number` to `AppDeps` for tests.
- [ ] **Step 6:** Implement `error-handler.ts`, mapping in this order:
  1. `AppError` keeps its own status, code and message
  2. `hasZodFastifySchemaValidationErrors(err)` → 400 `VALIDATION_ERROR` with flattened `details`, keys being the issue path joined by `.`
  3. `err.code === 'FST_ERR_CTP_INVALID_JSON_BODY'` or `err.statusCode === 400` from JSON parsing → 400 `VALIDATION_ERROR`, `details: { body: 'Invalid JSON' }`
  4. `FST_ERR_CTP_BODY_TOO_LARGE` → 413 `PAYLOAD_TOO_LARGE`, `'Request is too large'`
  5. `statusCode === 429` → passes through
  6. anything else → log at `error` level with the request ID and return 500 `INTERNAL_ERROR` `'Something went wrong'`

  Use `isResponseSerializationError` to log serializer bugs as 500.
- [ ] **Step 7:** Implement `loggerOptions`:
  - `level: config.logLevel`
  - `redact: { paths: ['req.headers.authorization','*.authorization','*.refreshToken','*.code','*.otp','*.accessToken','body.phone','*.phone'], censor: '[REDACTED]' }`
  - `transport: pino-pretty` only when `nodeEnv === 'development'`
- [ ] **Step 8:** Delete `src/smoke.test.ts`, then run `pnpm test && pnpm lint && pnpm typecheck`. Expected: all pass.
- [ ] **Step 9:** Commit `feat(backend): app skeleton with app error format, request IDs and log redaction` and push.

---

### Task 5: Database, migrations, health checks, test database

**Files:**
- Create: `backend/drizzle.config.ts`, `backend/src/db/client.ts`, `backend/src/db/schema.ts`, `backend/src/db/migrate.ts`, `backend/drizzle/0000_extensions.sql`, `backend/src/modules/health/routes.ts`, `backend/test/global-setup.ts`, `backend/test/helpers/app.ts`
- Modify: `backend/src/app.ts` (`db` becomes required; register health routes), `backend/vitest.config.ts` (`globalSetup`)
- Test: `backend/src/modules/health/health.test.ts`

**Interfaces:**
- Consumes: `buildApp`, `AppDeps`, `loadConfig`.
- Produces:
  ```ts
  // db/client.ts
  export type Db = PostgresJsDatabase<typeof schema> & { $client: Sql };
  export function createDb(databaseUrl: string, opts?: { max?: number; connectTimeoutSec?: number }): Db; // max 10, connect_timeout 2
  export async function pingDb(db: Db, timeoutMs?: number): Promise<boolean>; // default 2000, never throws
  export async function closeDb(db: Db): Promise<void>;
  // db/migrate.ts: runs drizzle migrations from ./drizzle using DATABASE_URL, then exits
  export async function runMigrations(databaseUrl: string): Promise<void>;
  // test/helpers/app.ts
  export async function buildTestApp(overrides?: Partial<AppDeps>): Promise<{ app: FastifyInstance; db: Db; close(): Promise<void> }>;
  export const testConfig: Config; // nodeEnv 'test', logLevel 'silent', jwtSecret 32 chars, databaseUrl from process.env.DATABASE_URL
  ```
- Routes:
  - `GET /health` returns 200 `{ status: 'ok' }`.
  - `GET /health/ready` returns 200 `{ status: 'ok', db: 'ok' }`, or 503 `{ error: 'Database unavailable', code: 'DB_UNAVAILABLE' }`.

- [ ] **Step 1:** Install the database packages:
  ```
  pnpm add -E drizzle-orm@0.45.4 postgres@4.2.0
  pnpm add -E -D drizzle-kit@0.31.11 @testcontainers/postgresql@12.2.2
  ```
- [ ] **Step 2:** Set up Testcontainers in `test/global-setup.ts`:
  - Start `new PostgreSqlContainer('postgres:18-alpine')` and set `process.env.DATABASE_URL` from `getConnectionUri()`.
  - Call `runMigrations(url)`.
  - Return a teardown that stops the container.
  - Wire it into `vitest.config.ts` as `globalSetup: ['test/global-setup.ts']` with `testTimeout: 30_000` and `hookTimeout: 120_000`.
- [ ] **Step 3: Write the failing tests** in `health.test.ts`:
  - `GET /health` gives 200 `{ status: 'ok' }`.
  - `GET /health/ready` gives 200 `{ status: 'ok', db: 'ok' }`.
  - Build an app whose `db` comes from `createDb('postgres://x:y@127.0.0.1:1/none')`. Then `/health/ready` gives 503 `{ error: 'Database unavailable', code: 'DB_UNAVAILABLE' }` in under 3000 ms, and `/health` gives 200 (review focus #4).
  - Run `SELECT extname FROM pg_extension WHERE extname = 'btree_gist'` against the test DB; it returns 1 row. This is needed for the no-double-booking constraint in spec §8.4.
- [ ] **Step 4:** Run `pnpm test src/modules/health`. Expected: FAIL, with modules not found.
- [ ] **Step 5:** Set up the schema and the first migration:
  - `schema.ts` exports no tables yet (`export {}`). Tables arrive with each later piece.
  - `drizzle.config.ts`: `dialect: 'postgresql'`, `schema: './src/db/schema.ts'`, `out: './drizzle'`.
  - Create the first migration with `pnpm drizzle-kit generate --custom --name extensions`, and put this in it:
    ```sql
    CREATE EXTENSION IF NOT EXISTS btree_gist;
    CREATE EXTENSION IF NOT EXISTS pgcrypto;
    ```
- [ ] **Step 6:** Implement `createDb`, `pingDb` (`select 1` raced against the timeout), `closeDb`, `runMigrations` (`drizzle-orm/postgres-js/migrator`), the health routes, and `buildTestApp`.
- [ ] **Step 7:** Run `pnpm test`. Expected: all tests pass, including Task 3 and Task 4.
- [ ] **Step 8:** Commit `feat(backend): postgres connection, migrations, health checks and test database` and push.

---

### Task 6: Server entry, Docker and local dev

**Files:**
- Create: `backend/src/server.ts`, `backend/Dockerfile`, `backend/.dockerignore`, `backend/docker-compose.yml`, `backend/.env.example`
- Modify: `backend/src/app.ts` (Swagger in non-production)
- Test: `backend/src/app.docs.test.ts`

**Interfaces:**
- Consumes: `loadConfig`, `ConfigError`, `createDb`, `closeDb`, `buildApp`.
- Produces:
  - `pnpm dev` serves on `:3000`.
  - `docker compose up` runs `postgres:18-alpine` (port `5432`, volume `pgdata`, healthcheck `pg_isready`) and `api` (built from the Dockerfile, depends on a healthy db, runs migrations then the server, port `3000`).
  - OpenAPI is served at `/docs` (UI) and `/docs/json` when `nodeEnv !== 'production'`.

- [ ] **Step 1:** Install the docs packages:
  ```
  pnpm add -E @fastify/swagger@9.9.6 @fastify/swagger-ui@6.1.5
  ```
- [ ] **Step 2: Write the failing test** in `app.docs.test.ts`:
  - In the `test` env, `GET /docs/json` gives 200 and `json.openapi` starts with `3.`.
  - In an app built with `nodeEnv: 'production'`, `GET /docs/json` gives 404 `{ code: 'NOT_FOUND' }`.
- [ ] **Step 3:** Register swagger with `jsonSchemaTransform` from `fastify-type-provider-zod`, info `{ title: 'BookEthio API', version: '1.0.0' }`, and swagger-ui at `/docs`, only when not in production. Run the test. Expected: PASS.
- [ ] **Step 4:** Implement `server.ts`:
  - Call `loadConfig(process.env)`. On `ConfigError`, print `Invalid configuration:\n- <issue>` per issue to stderr and `process.exit(1)` (review focus #5).
  - Then `createDb`, `buildApp`, `listen({ port, host })`.
  - On `SIGINT`/`SIGTERM`: `app.close()`, then `closeDb`, then exit 0. Force-exit 1 after 10 s.
- [ ] **Step 5:** Verify the startup failure by hand. Run `cd backend && env -i PATH=$PATH node --import tsx src/server.ts; echo "exit=$?"`. Expected: an `Invalid configuration:` list with `DATABASE_URL` and `JWT_SECRET` lines, then `exit=1`, and no stack trace.
- [ ] **Step 6:** Write the Dockerfile and Compose files:
  - **Dockerfile:**
    - `deps` stage: `node:26-alpine`, `corepack enable`, `pnpm install --frozen-lockfile`
    - `build` stage: `pnpm build`
    - `runtime` stage: `node:26-alpine`, `NODE_ENV=production`, prod dependencies only, copy `dist` and `drizzle`, `USER node`, `EXPOSE 3000`, `HEALTHCHECK` using `wget -qO- http://127.0.0.1:3000/health`, and `CMD ["sh","-c","node dist/db/migrate.js && node dist/server.js"]`
  - **`.dockerignore`:** `node_modules`, `dist`, `coverage`, `.env*`, `*.test.ts`, `test`
  - **`.env.example`:** every variable from Task 3 with placeholder values and a comment on each. `JWT_SECRET=change-me-to-a-random-64-char-string`.
- [ ] **Step 7:** Verify Docker:
  - Run `cd backend && cp .env.example .env` and set a 64-character `JWT_SECRET` (`openssl rand -hex 32`).
  - Run `docker compose up -d --build`, then `curl -s localhost:3000/health/ready`. Expected: `{"status":"ok","db":"ok"}`.
  - Run `docker compose exec api id -u`. Expected: not `0`.
  - Run `docker compose down`.
- [ ] **Step 8:** Commit `feat(backend): server entry, graceful shutdown, API docs and Docker setup` and push.

---

### Task 7: CI, CodeQL, Dependabot

**Files:**
- Create: `.github/workflows/ci.yml`, `.github/workflows/codeql.yml`, `.github/dependabot.yml`

**Interfaces:**
- Produces: required checks named `backend`, `app`, `secrets` and `docker` on every push and pull request.

- [ ] **Step 1:** Write `ci.yml`. It triggers on `push` to `main` and on all `pull_request`s, with `concurrency` cancelling older runs. Jobs:
  - **`backend`** (ubuntu-latest, `working-directory: backend`):
    1. checkout
    2. `pnpm/action-setup`
    3. `actions/setup-node` with `node-version-file: backend/.nvmrc` and `cache: pnpm`
    4. `pnpm install --frozen-lockfile`
    5. `pnpm format:check`
    6. `pnpm lint`
    7. `pnpm typecheck`
    8. `pnpm test:coverage` (Testcontainers uses the runner's Docker)
    9. `pnpm build`
    10. upload `coverage/` as an artifact
  - **`app`:** `subosito/flutter-action` with `channel: stable`, then `flutter pub get` and `flutter analyze --no-fatal-infos` in `app/`.
  - **`secrets`:** `gitleaks/gitleaks-action` with `fetch-depth: 0`.
  - **`docker`:** needs `backend`; runs `docker build backend` (no push).
- [ ] **Step 2:** Write `codeql.yml` for `javascript-typescript` on push/PR to `main` plus a weekly schedule. Write `dependabot.yml` with weekly updates for `npm` (`/backend`, grouped minor and patch), `npm` (`/`), `github-actions` (`/`), `docker` (`/backend`) and `pub` (`/app`).
- [ ] **Step 3:** Commit `ci: add CI, CodeQL and Dependabot` and push.
- [ ] **Step 4:** Verify the run with `gh run watch --exit-status $(gh run list --branch feat/backend-foundation --limit 1 --json databaseId -q '.[0].databaseId')`. Expected: all four jobs succeed. If a job fails, fix it, commit `ci: …` or `fix: …`, push, and watch again.

---

### Task 8: Docs, progress, merge

**Files:**
- Create: `backend/README.md`, `docs/adr/0001-backend-stack.md`, `docs/adr/0002-money-in-santim.md`, `docs/adr/0003-time-zone-addis-ababa.md`, `.vscode/extensions.json`
- Modify: `README.md` (progress), `docs/ROADMAP.md`

- [ ] **Step 1:** Write `backend/README.md` covering:
  - prerequisites (Node 26, pnpm, Docker)
  - first run: `cp .env.example .env`, `docker compose up -d db`, `pnpm install`, `pnpm db:migrate`, `pnpm dev`
  - running the app against it (`flutter run --dart-define=API_URL=http://<LAN-IP>:3000`)
  - the scripts table and the test commands
  - where the API docs are (`http://localhost:3000/docs`)
- [ ] **Step 2:** Write the three ADRs (context, decision, consequences; one screen each), copying the decisions from spec §3, §8.1 money, and §4 time zone. Write `.vscode/extensions.json` recommending `dbaeumer.vscode-eslint`, `esbenp.prettier-vscode`, `vitest.explorer` and `Dart-Code.flutter`.
- [ ] **Step 3:** Update `README.md`:
  - Step 1 status: `🟡 Piece 1/5 (foundation) done`.
  - Overall: `9%`. Step 0 is 2%, and step 1 is weighted 35% with five pieces at 6% each plus 5% for the end-to-end check, so 2 + 6 = 8, plus about 1 for the approved design.
  - Add the "Done so far" line.

  In `docs/ROADMAP.md`, mark the tooling and CI items as done.
- [ ] **Step 4:** Commit `docs: backend README, ADRs and progress update` and push.
- [ ] **Step 5:** Run `gh pr create --base main --title "Backend foundation: toolchain, errors, database, health, Docker, CI" --body …`. The body summarizes what was built and how it was verified. No Claude attribution line, per the owner.
- [ ] **Step 6:** After CI is green on the PR, run `gh pr merge --squash --delete-branch`, then `git switch main && git pull`.
