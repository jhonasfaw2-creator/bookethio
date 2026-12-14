import type { FastifyInstance } from 'fastify';
import type { ZodTypeProvider } from 'fastify-type-provider-zod';
import type { AppDeps } from '../../app.js';
import { AvailabilityService } from '../bookings/availability.service.js';
import { slotsQuery, slotsResponse } from '../bookings/schemas.js';
import { PublicProvidersService } from './public.service.js';
import {
  listProvidersQuery,
  providerDetailResponse,
  providerIdParams,
  providerSlugParams,
  providerListResponse,
} from './schemas.js';

/** What customers browse; no sign-in needed. */
export function providerPublicRoutes(app: FastifyInstance, deps: AppDeps): void {
  const providers = new PublicProvidersService(deps);
  const availability = new AvailabilityService(deps);
  const r = app.withTypeProvider<ZodTypeProvider>();
  const tags = ['providers'];

  r.get(
    '/providers',
    { schema: { tags, querystring: listProvidersQuery, response: { 200: providerListResponse } } },
    (request) => providers.list(request.query),
  );

  r.get(
    '/providers/by-slug/:slug',
    { schema: { tags, params: providerSlugParams, response: { 200: providerDetailResponse } } },
    (request) => providers.detailBySlug(request.params.slug),
  );

  r.get(
    '/providers/:id',
    { schema: { tags, params: providerIdParams, response: { 200: providerDetailResponse } } },
    (request) => providers.detail(request.params.id),
  );

  r.get(
    '/providers/:id/availability',
    {
      schema: {
        tags,
        params: providerIdParams,
        querystring: slotsQuery,
        response: { 200: slotsResponse },
      },
    },
    (request) =>
      availability.forProvider(
        request.params.id,
        request.query.serviceId,
        request.query.days,
        request.query.party,
      ),
  );
}
