import { createHash } from 'node:crypto';
import { and, eq, lte } from 'drizzle-orm';
import type { Db, Tx } from '../db/client.js';
import { idempotencyKeys } from '../db/schema.js';
import { badRequest, conflict } from './errors.js';

/** A key is remembered this long (Stripe and brandur.org both use 24 hours). */
export const IDEMPOTENCY_TTL_MS = 24 * 60 * 60 * 1000;

/** JSON with object keys sorted, so `{a, b}` and `{b, a}` look the same. */
function canonical(value: unknown): string {
  if (Array.isArray(value)) return `[${value.map(canonical).join(',')}]`;
  if (value !== null && typeof value === 'object') {
    const entries = Object.entries(value as Record<string, unknown>)
      .filter(([, v]) => v !== undefined)
      .sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0));
    return `{${entries.map(([k, v]) => `${JSON.stringify(k)}:${canonical(v)}`).join(',')}}`;
  }
  // JSON.stringify(undefined) is undefined at runtime; inside objects those keys are dropped above.
  return value === undefined ? 'null' : JSON.stringify(value);
}

/** Identifies a request: same method, path and body give the same fingerprint. */
export function requestFingerprint(method: string, path: string, body: unknown): string {
  return createHash('sha256')
    .update(`${method} ${path}\n${canonical(body)}`)
    .digest('hex');
}

export interface IdempotencyOptions {
  userId: string;
  /** The client's `Idempotency-Key`. Without one, the work simply runs. */
  key: string | undefined;
  fingerprint: string;
  now: Date;
}

export interface Answer<T> {
  code: number;
  body: T;
}

/**
 * Runs `work` once per (user, key). The key is claimed and the work done in one transaction:
 * a second request with the same key waits on the unique index until the first commits, then
 * replays its saved answer. If the work fails, the claim rolls back with it, so a retry runs
 * fresh: a failed request created nothing.
 */
export async function withIdempotency<T>(
  db: Db,
  opts: IdempotencyOptions,
  work: (tx: Tx) => Promise<Answer<T>>,
): Promise<Answer<T> & { replayed: boolean }> {
  const { key } = opts;
  if (key === undefined) {
    return { ...(await db.transaction(work)), replayed: false };
  }
  return db.transaction(async (tx) => {
    const mine = and(eq(idempotencyKeys.userId, opts.userId), eq(idempotencyKeys.key, key));
    const expiredBefore = new Date(opts.now.getTime() - IDEMPOTENCY_TTL_MS);
    await tx
      .delete(idempotencyKeys)
      .where(and(mine, lte(idempotencyKeys.createdAt, expiredBefore)));

    const [claimed] = await tx
      .insert(idempotencyKeys)
      .values({ userId: opts.userId, key, requestHash: opts.fingerprint, createdAt: opts.now })
      .onConflictDoNothing()
      .returning({ id: idempotencyKeys.id });

    if (!claimed) {
      const [saved] = await tx.select().from(idempotencyKeys).where(mine);
      if (saved?.responseCode === undefined || saved.responseCode === null) {
        // Only reachable if the row vanished between statements; treat as a fresh conflict.
        throw conflict('IDEMPOTENCY_KEY_REUSED', 'Please try again.');
      }
      if (saved.requestHash !== opts.fingerprint) {
        throw conflict(
          'IDEMPOTENCY_KEY_REUSED',
          'This request key was already used for a different request.',
        );
      }
      return { code: saved.responseCode, body: saved.responseBody as T, replayed: true };
    }

    const answer = await work(tx);
    await tx
      .update(idempotencyKeys)
      .set({ responseCode: answer.code, responseBody: answer.body })
      .where(eq(idempotencyKeys.id, claimed.id));
    return { ...answer, replayed: false };
  });
}

/** Deletes keys older than 24 hours. Returns how many were removed. */
export async function pruneIdempotencyKeys(db: Db, now: Date): Promise<number> {
  const rows = await db
    .delete(idempotencyKeys)
    .where(lte(idempotencyKeys.createdAt, new Date(now.getTime() - IDEMPOTENCY_TTL_MS)))
    .returning({ id: idempotencyKeys.id });
  return rows.length;
}

const KEY_FORMAT = /^[A-Za-z0-9_-]{1,100}$/;

/** The request's `Idempotency-Key` header, checked; undefined when absent. */
export function readIdempotencyKey(headers: Record<string, unknown>): string | undefined {
  const raw = headers['idempotency-key'];
  if (raw === undefined) return undefined;
  if (typeof raw !== 'string' || !KEY_FORMAT.test(raw)) {
    throw badRequest('VALIDATION_ERROR', 'Validation failed', {
      idempotencyKey: 'Use 1 to 100 letters, digits, "-" or "_"',
    });
  }
  return raw;
}
