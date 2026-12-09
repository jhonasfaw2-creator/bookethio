import type { FastifyInstance } from 'fastify';
import type { ZodTypeProvider } from 'fastify-type-provider-zod';
import type { AppDeps } from '../../app.js';
import { authOf, requireAuth } from '../../lib/auth/guard.js';
import { bookingIdParams } from '../bookings/schemas.js';
import { providerIdParams } from '../providers/schemas.js';
import {
  createReviewBody,
  replyBody,
  reviewIdParams,
  reviewListQuery,
  reviewListResponse,
  reviewResponse,
} from './schemas.js';
import { ReviewService } from './service.js';

export function reviewRoutes(app: FastifyInstance, deps: AppDeps): void {
  const service = new ReviewService(deps);
  const r = app.withTypeProvider<ZodTypeProvider>();
  const tags = ['reviews'];

  r.post(
    '/bookings/:id/review',
    {
      onRequest: requireAuth(deps, { roles: ['CUSTOMER', 'PROVIDER'] }),
      schema: {
        tags,
        params: bookingIdParams,
        body: createReviewBody,
        response: { 201: reviewResponse },
      },
    },
    async (request, reply) => {
      const created = await service.create(authOf(request).user, request.params.id, request.body);
      return reply.status(201).send(created);
    },
  );

  r.get(
    '/providers/:id/reviews',
    {
      schema: {
        tags,
        params: providerIdParams,
        querystring: reviewListQuery,
        response: { 200: reviewListResponse },
      },
    },
    (request) =>
      service.listForBusiness(request.params.id, request.query.limit, request.query.offset),
  );

  r.post(
    '/providers/me/reviews/:id/reply',
    {
      onRequest: requireAuth(deps, { roles: ['PROVIDER'] }),
      schema: { tags, params: reviewIdParams, body: replyBody, response: { 200: reviewResponse } },
    },
    (request) => service.reply(authOf(request).user, request.params.id, request.body.reply),
  );
}
