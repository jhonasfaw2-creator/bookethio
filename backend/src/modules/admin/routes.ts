import type { FastifyInstance } from 'fastify';
import type { ZodTypeProvider } from 'fastify-type-provider-zod';
import type { AppDeps } from '../../app.js';
import { authOf, requireAuth } from '../../lib/auth/guard.js';
import {
  adminUserResponse,
  adminUsersResponse,
  idParams,
  userStatusBody,
  usersQuery,
} from './schemas.js';
import { AdminUsersService } from './users.service.js';

/**
 * `/admin/*`. Every route checks for the ADMIN role on every request, read from the database
 * (deny by default: OWASP Authorization Cheat Sheet). Every change is written to the audit log.
 */
export function adminRoutes(app: FastifyInstance, deps: AppDeps): void {
  const onRequest = requireAuth(deps, { roles: ['ADMIN'] });
  const r = app.withTypeProvider<ZodTypeProvider>();
  const tags = ['admin'];
  const usersSvc = new AdminUsersService(deps);

  r.get(
    '/admin/users',
    { onRequest, schema: { tags, querystring: usersQuery, response: { 200: adminUsersResponse } } },
    async (request) => ({ users: await usersSvc.list(request.query) }),
  );

  r.patch(
    '/admin/users/:id/status',
    {
      onRequest,
      schema: {
        tags,
        params: idParams,
        body: userStatusBody,
        response: { 200: adminUserResponse },
      },
    },
    (request) => usersSvc.setActive(authOf(request).user, request.params.id, request.body.isActive),
  );
}
