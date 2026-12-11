import { and, eq } from 'drizzle-orm';
import type { FastifyInstance } from 'fastify';
import type { ZodTypeProvider } from 'fastify-type-provider-zod';
import { z } from 'zod';
import type { AppDeps } from '../../app.js';
import { deviceTokens } from '../../db/schema.js';
import { authOf, requireAuth } from '../../lib/auth/guard.js';

/** The phone's push address: a Firebase Installation ID (~22 characters); leave room. */
const pushToken = z.string().trim().min(1).max(4096);

const registerBody = z.object({
  token: pushToken,
  platform: z.enum(['android', 'ios', 'web']),
});
const unregisterBody = z.object({ token: pushToken });

/**
 * `/me/devices`: the phones that get this person's push notifications. The app registers its
 * Firebase Installation ID after sign-in and whenever Firebase reports it, and removes it on
 * sign-out.
 */
export function deviceRoutes(app: FastifyInstance, deps: AppDeps): void {
  const onRequest = requireAuth(deps);
  const r = app.withTypeProvider<ZodTypeProvider>();
  const tags = ['notifications'];

  r.post(
    '/me/devices',
    { onRequest, schema: { tags, body: registerBody, response: { 204: z.null() } } },
    async (request, reply) => {
      const { user } = authOf(request);
      const now = deps.now?.() ?? new Date();
      // A token belongs to one phone. If that phone signed in to another account before, the
      // token moves to this one, so pushes never reach the previous account's owner.
      await deps.db
        .insert(deviceTokens)
        .values({ userId: user.id, token: request.body.token, platform: request.body.platform })
        .onConflictDoUpdate({
          target: deviceTokens.token,
          set: { userId: user.id, platform: request.body.platform, updatedAt: now },
        });
      return reply.code(204).send(null);
    },
  );

  r.delete(
    '/me/devices',
    { onRequest, schema: { tags, body: unregisterBody, response: { 204: z.null() } } },
    async (request, reply) => {
      const { user } = authOf(request);
      await deps.db
        .delete(deviceTokens)
        .where(and(eq(deviceTokens.token, request.body.token), eq(deviceTokens.userId, user.id)));
      return reply.code(204).send(null);
    },
  );
}
