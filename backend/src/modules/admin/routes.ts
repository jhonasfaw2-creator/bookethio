import type { FastifyInstance } from 'fastify';
import type { ZodTypeProvider } from 'fastify-type-provider-zod';
import type { AppDeps } from '../../app.js';
import { authOf, requireAuth } from '../../lib/auth/guard.js';
import { AdminBookingsService } from './bookings.service.js';
import { AdminBusinessesService } from './businesses.service.js';
import { AdminCategoriesService } from './categories.service.js';
import { AdminOverviewService } from './overview.service.js';
import {
  adminOverviewResponse,
  adminReportsResponse,
  adminCategoriesResponse,
  adminCategoryResponse,
  createCategoryBody,
  updateCategoryBody,
  adminBookingsResponse,
  bookingsQuery,
  adminBusinessResponse,
  adminBusinessesResponse,
  businessStatusBody,
  businessesQuery,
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
  const businessesSvc = new AdminBusinessesService(deps);
  const bookingsSvc = new AdminBookingsService(deps);
  const categoriesSvc = new AdminCategoriesService(deps);
  const overviewSvc = new AdminOverviewService(deps);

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

  r.get(
    '/admin/businesses',
    {
      onRequest,
      schema: { tags, querystring: businessesQuery, response: { 200: adminBusinessesResponse } },
    },
    async (request) => ({ businesses: await businessesSvc.list(request.query) }),
  );

  r.patch(
    '/admin/businesses/:id/status',
    {
      onRequest,
      schema: {
        tags,
        params: idParams,
        body: businessStatusBody,
        response: { 200: adminBusinessResponse },
      },
    },
    (request) =>
      businessesSvc.setStatus(authOf(request).user, request.params.id, request.body.status),
  );

  r.get(
    '/admin/bookings',
    {
      onRequest,
      schema: { tags, querystring: bookingsQuery, response: { 200: adminBookingsResponse } },
    },
    async (request) => ({ bookings: await bookingsSvc.list(request.query) }),
  );

  r.get(
    '/admin/categories',
    { onRequest, schema: { tags, response: { 200: adminCategoriesResponse } } },
    async () => ({ categories: await categoriesSvc.list() }),
  );

  r.post(
    '/admin/categories',
    {
      onRequest,
      schema: { tags, body: createCategoryBody, response: { 201: adminCategoryResponse } },
    },
    async (request, reply) =>
      reply.status(201).send(await categoriesSvc.create(authOf(request).user, request.body)),
  );

  r.patch(
    '/admin/categories/:id',
    {
      onRequest,
      schema: {
        tags,
        params: idParams,
        body: updateCategoryBody,
        response: { 200: adminCategoryResponse },
      },
    },
    (request) => categoriesSvc.update(authOf(request).user, request.params.id, request.body),
  );

  r.get(
    '/admin/overview',
    { onRequest, schema: { tags, response: { 200: adminOverviewResponse } } },
    () => overviewSvc.overview(),
  );

  r.get(
    '/admin/reports',
    { onRequest, schema: { tags, response: { 200: adminReportsResponse } } },
    () => overviewSvc.reports(),
  );
}
