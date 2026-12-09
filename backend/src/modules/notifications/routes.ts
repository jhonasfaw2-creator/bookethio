import type { FastifyInstance } from 'fastify';
import type { ZodTypeProvider } from 'fastify-type-provider-zod';
import type { AppDeps } from '../../app.js';
import { authOf, requireAuth } from '../../lib/auth/guard.js';
import {
  notificationIdParams,
  notificationListQuery,
  notificationListResponse,
  notificationResponse,
  prefsBody,
  prefsResponse,
  readAllResponse,
} from './schemas.js';
import { NotificationsService } from './service.js';

/** `/me/notifications*`: the signed-in user's in-app notifications. */
export function notificationRoutes(app: FastifyInstance, deps: AppDeps): void {
  const service = new NotificationsService(deps);
  const onRequest = requireAuth(deps);
  const r = app.withTypeProvider<ZodTypeProvider>();
  const tags = ['notifications'];

  r.get(
    '/me/notifications',
    {
      onRequest,
      schema: {
        tags,
        querystring: notificationListQuery,
        response: { 200: notificationListResponse },
      },
    },
    (request) => service.list(authOf(request).user.id, request.query.limit, request.query.offset),
  );

  // Static path, so it wins over `/me/notifications/:id/read` whatever the order.
  r.patch(
    '/me/notifications/read-all',
    { onRequest, schema: { tags, response: { 200: readAllResponse } } },
    (request) => service.markAllRead(authOf(request).user.id),
  );

  r.patch(
    '/me/notifications/:id/read',
    {
      onRequest,
      schema: { tags, params: notificationIdParams, response: { 200: notificationResponse } },
    },
    (request) => service.markRead(authOf(request).user.id, request.params.id),
  );

  r.get(
    '/me/notifications/preferences',
    { onRequest, schema: { tags, response: { 200: prefsResponse } } },
    (request) => service.getPrefs(authOf(request).user.id),
  );

  r.put(
    '/me/notifications/preferences',
    { onRequest, schema: { tags, body: prefsBody, response: { 200: prefsResponse } } },
    async (request, reply) =>
      reply
        .type('application/json')
        .send(
          await service.setPrefs(authOf(request).user.id, request.body.inAppNotificationsEnabled),
        ),
  );
}
