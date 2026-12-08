import type { FastifyInstance } from 'fastify';
import type { ZodTypeProvider } from 'fastify-type-provider-zod';
import type { AppDeps } from '../../app.js';
import { PublicProvidersService } from './public.service.js';
import {
  listProvidersQuery,
  providerDetailResponse,
  providerIdParams,
  providerListResponse,
} from './schemas.js';

/** What customers browse; no sign-in needed. */
export function providerPublicRoutes(app: FastifyInstance, deps: AppDeps): void {
  const providers = new PublicProvidersService(deps);
  const r = app.withTypeProvider<ZodTypeProvider>();
  const tags = ['providers'];

  r.get(
    '/providers',
    { schema: { tags, querystring: listProvidersQuery, response: { 200: providerListResponse } } },
    (request) => providers.list(request.query),
  );

  r.get(
    '/providers/:id',
    { schema: { tags, params: providerIdParams, response: { 200: providerDetailResponse } } },
    (request) => providers.detail(request.params.id),
  );
}
