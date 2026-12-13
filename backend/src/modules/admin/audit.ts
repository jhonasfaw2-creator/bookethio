import { desc, eq } from 'drizzle-orm';
import type { Executor } from '../../db/client.js';
import { adminAuditLog, users } from '../../db/schema.js';

export type AuditAction =
  | 'USER_SUSPENDED'
  | 'USER_REACTIVATED'
  | 'BUSINESS_STATUS_CHANGED'
  | 'CATEGORY_CREATED'
  | 'CATEGORY_UPDATED'
  | 'REFUND_RETRIED'
  | 'REFUND_RESOLVED'
  | 'DISPUTE_DECIDED'
  | 'PAYOUT_RECORDED'
  | 'REVIEW_HIDDEN'
  | 'REVIEW_KEPT';

export interface AuditEntry {
  adminId: string;
  action: AuditAction;
  entityType: 'USER' | 'BUSINESS' | 'CATEGORY' | 'REFUND' | 'DISPUTE' | 'REVIEW';
  entityId: string;
  /** Ids and statuses only, never personal data. */
  details?: Record<string, unknown>;
}

/** Records an admin change. Call it with the transaction that makes the change. */
export async function recordAudit(exec: Executor, entry: AuditEntry, at: Date): Promise<void> {
  await exec
    .insert(adminAuditLog)
    .values({ ...entry, details: entry.details ?? null, createdAt: at });
}

export interface ActivityItem {
  id: string;
  adminName: string;
  action: string;
  entityType: string;
  entityId: string;
  createdAt: string;
}

/** The newest admin actions, for the overview and reports screens. */
export async function recentActivity(exec: Executor, limit: number): Promise<ActivityItem[]> {
  const rows = await exec
    .select({ entry: adminAuditLog, adminName: users.name })
    .from(adminAuditLog)
    .innerJoin(users, eq(users.id, adminAuditLog.adminId))
    .orderBy(desc(adminAuditLog.createdAt), desc(adminAuditLog.id))
    .limit(limit);
  return rows.map(({ entry, adminName }) => ({
    id: entry.id,
    adminName: adminName ?? 'Admin',
    action: entry.action,
    entityType: entry.entityType,
    entityId: entry.entityId,
    createdAt: entry.createdAt.toISOString(),
  }));
}
