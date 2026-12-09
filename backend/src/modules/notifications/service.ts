import { and, count, desc, eq, isNull } from 'drizzle-orm';
import type { AppDeps } from '../../app.js';
import type { Executor } from '../../db/client.js';
import { notificationPrefs, notifications, type Notification } from '../../db/schema.js';
import { notFound } from '../../lib/errors.js';
import { isUuid } from '../../lib/uuid.js';
import type { NotificationResponse, NotificationType } from './schemas.js';

export interface NewNotification {
  userId: string;
  type: NotificationType;
  title: string;
  body: string;
  bookingId: string | null;
}

/**
 * Creates an in-app notification, unless the user turned them off. Call it with the same
 * transaction as the booking change, so a notification exists exactly when the change does.
 */
export async function notify(exec: Executor, n: NewNotification, at: Date): Promise<void> {
  const [prefs] = await exec
    .select({ on: notificationPrefs.inAppEnabled })
    .from(notificationPrefs)
    .where(eq(notificationPrefs.userId, n.userId));
  if (prefs && !prefs.on) return;
  await exec.insert(notifications).values({ ...n, createdAt: at });
}

export function toNotification(n: Notification): NotificationResponse {
  return {
    id: n.id,
    type: n.type as NotificationType,
    title: n.title,
    body: n.body,
    bookingId: n.bookingId,
    readAt: n.readAt?.toISOString() ?? null,
    createdAt: n.createdAt.toISOString(),
  };
}

/** A user's own notifications and their on/off setting. */
export class NotificationsService {
  constructor(private readonly deps: AppDeps) {}

  private now(): Date {
    return this.deps.now?.() ?? new Date();
  }

  async list(userId: string, limit: number, offset: number) {
    const { db } = this.deps;
    const mine = eq(notifications.userId, userId);
    const [rows, [unread]] = await Promise.all([
      db
        .select()
        .from(notifications)
        .where(mine)
        .orderBy(desc(notifications.createdAt), desc(notifications.id))
        .limit(limit)
        .offset(offset),
      db
        .select({ n: count() })
        .from(notifications)
        .where(and(mine, isNull(notifications.readAt))),
    ]);
    return { notifications: rows.map(toNotification), unreadCount: unread?.n ?? 0 };
  }

  async markRead(userId: string, id: string): Promise<NotificationResponse> {
    if (!isUuid(id)) throw notFound('Notification not found');
    const { db } = this.deps;
    const where = and(eq(notifications.id, id), eq(notifications.userId, userId));
    await db
      .update(notifications)
      .set({ readAt: this.now() })
      .where(and(where, isNull(notifications.readAt)));
    const [row] = await db.select().from(notifications).where(where);
    if (!row) throw notFound('Notification not found');
    return toNotification(row);
  }

  async markAllRead(userId: string): Promise<{ updated: number }> {
    const rows = await this.deps.db
      .update(notifications)
      .set({ readAt: this.now() })
      .where(and(eq(notifications.userId, userId), isNull(notifications.readAt)))
      .returning({ id: notifications.id });
    return { updated: rows.length };
  }

  async getPrefs(userId: string) {
    const [row] = await this.deps.db
      .select()
      .from(notificationPrefs)
      .where(eq(notificationPrefs.userId, userId));
    return { inAppNotificationsEnabled: row?.inAppEnabled ?? true };
  }

  async setPrefs(userId: string, enabled: boolean) {
    await this.deps.db
      .insert(notificationPrefs)
      .values({ userId, inAppEnabled: enabled })
      .onConflictDoUpdate({ target: notificationPrefs.userId, set: { inAppEnabled: enabled } });
    return { inAppNotificationsEnabled: enabled };
  }
}
