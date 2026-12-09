import { and, desc, eq, isNull, type SQL } from 'drizzle-orm';
import type { AppDeps } from '../../app.js';
import { refreshTokens, users, type User } from '../../db/schema.js';
import { conflict, notFound } from '../../lib/errors.js';
import { containsAny } from '../../lib/like.js';
import { nowFrom } from '../../lib/now.js';
import { single } from '../../lib/rows.js';
import { isUuid } from '../../lib/uuid.js';
import { recordAudit } from './audit.js';
import type { AdminUserResponse, UsersQuery } from './schemas.js';

export function toAdminUser(u: User): AdminUserResponse {
  return {
    id: u.id,
    name: u.name ?? '',
    phone: u.phone,
    email: '',
    // Mid-signup users have no role yet; the app's parser treats them as customers.
    role: u.role ?? 'CUSTOMER',
    createdAt: u.createdAt.toISOString(),
    isActive: u.isActive,
  };
}

/** The users list and account suspension. */
export class AdminUsersService {
  constructor(private readonly deps: AppDeps) {}

  async list(query: UsersQuery): Promise<AdminUserResponse[]> {
    const filters: SQL[] = [];
    if (query.role) filters.push(eq(users.role, query.role));
    if (query.q) filters.push(containsAny(query.q, [users.name, users.phone]));
    const rows = await this.deps.db
      .select()
      .from(users)
      .where(and(...filters))
      .orderBy(desc(users.createdAt), desc(users.id))
      .limit(query.limit)
      .offset(query.offset);
    return rows.map(toAdminUser);
  }

  /**
   * Suspends or restores an account. Suspending also bumps the token version and revokes every
   * refresh token, so the person is signed out everywhere on their next request.
   */
  async setActive(admin: User, id: string, isActive: boolean): Promise<AdminUserResponse> {
    if (!isUuid(id)) throw notFound('User not found');
    if (id === admin.id) {
      throw conflict('CANNOT_CHANGE_SELF', "You can't change your own account's status.");
    }
    const now = nowFrom(this.deps);
    return this.deps.db.transaction(async (tx) => {
      const [current] = await tx.select().from(users).where(eq(users.id, id)).for('update');
      if (!current) throw notFound('User not found');
      if (current.isActive === isActive) return toAdminUser(current);

      const updated = single(
        await tx
          .update(users)
          .set(
            isActive
              ? { isActive, updatedAt: now }
              : { isActive, tokenVersion: current.tokenVersion + 1, updatedAt: now },
          )
          .where(eq(users.id, id))
          .returning(),
        notFound('User not found'),
      );
      if (!isActive) {
        await tx
          .update(refreshTokens)
          .set({ revokedAt: now })
          .where(and(eq(refreshTokens.userId, id), isNull(refreshTokens.revokedAt)));
      }
      await recordAudit(
        tx,
        {
          adminId: admin.id,
          action: isActive ? 'USER_REACTIVATED' : 'USER_SUSPENDED',
          entityType: 'USER',
          entityId: id,
        },
        now,
      );
      return toAdminUser(updated);
    });
  }
}
