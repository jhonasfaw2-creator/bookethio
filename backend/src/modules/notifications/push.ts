import { and, eq, inArray, isNull, lte, sql } from 'drizzle-orm';
import type { Db } from '../../db/client.js';
import { deviceTokens, notifications, type Notification } from '../../db/schema.js';
import type { PushSender } from '../../lib/push.js';

/** A notification older than this is history, not news: it is not pushed. */
const PUSH_FRESH_MS = 60 * 60_000;
/** Notifications claimed per run. The job runs every few seconds. */
const BATCH = 100;

export interface PushDeps {
  db: Db;
  push: PushSender;
  log: { error: (obj: object, msg: string) => void };
}

/**
 * Pushes in-app notifications to their person's phones: the transactional outbox pattern
 * (https://microservices.io/patterns/data/transactional-outbox.html). `notify` writes the
 * notification in the same transaction as the booking change; this job picks it up after it
 * commits, so a push never announces a change that was rolled back.
 *
 * Rows are claimed with `FOR UPDATE SKIP LOCKED` and marked in the same statement, so two servers
 * never push the same notification. Each is handled once: a failed push is logged, not retried
 * (a late "booking confirmed" is worse than none; the notification is still in the app).
 * Returns how many notifications were handled.
 */
export async function sendPushes(deps: PushDeps, now: Date): Promise<number> {
  if (!deps.push.enabled) return 0;
  const { db } = deps;
  const freshSince = new Date(now.getTime() - PUSH_FRESH_MS);

  // Too old to be news: mark handled without pushing.
  await db
    .update(notifications)
    .set({ pushedAt: now })
    .where(and(isNull(notifications.pushedAt), lte(notifications.createdAt, freshSince)));

  const waiting = db
    .select({ id: notifications.id })
    .from(notifications)
    .where(isNull(notifications.pushedAt))
    .orderBy(notifications.createdAt)
    .limit(BATCH)
    .for('update', { skipLocked: true });
  const claimed: Notification[] = await db
    .update(notifications)
    .set({ pushedAt: now })
    .where(inArray(notifications.id, sql`(${waiting})`))
    .returning();
  if (claimed.length === 0) return 0;

  const phones = await db
    .select()
    .from(deviceTokens)
    .where(
      inArray(
        deviceTokens.userId,
        claimed.map((n) => n.userId),
      ),
    );

  for (const n of claimed) {
    for (const phone of phones.filter((p) => p.userId === n.userId)) {
      try {
        const result = await deps.push.send(phone.token, {
          title: n.title,
          body: n.body,
          data: {
            notificationId: n.id,
            type: n.type,
            ...(n.bookingId !== null && { bookingId: n.bookingId }),
          },
        });
        if (result === 'invalid-token') {
          await db.delete(deviceTokens).where(eq(deviceTokens.id, phone.id));
        }
      } catch (err) {
        deps.log.error({ err, notificationId: n.id }, 'push failed');
      }
    }
  }
  return claimed.length;
}
