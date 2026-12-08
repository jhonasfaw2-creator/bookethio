import type { FastifyInstance } from 'fastify';
import type { ZodTypeProvider } from 'fastify-type-provider-zod';
import type { AppDeps } from '../../app.js';
import { authOf, requireAuth } from '../../lib/auth/guard.js';
import { BusinessService } from './business.service.js';
import { createBusinessBody, myBusinessResponse, updateBusinessBody } from './schemas.js';

/** `/providers/me/*`: the signed-in provider's own business. Registered before `/providers/:id`. */
export function providerMeRoutes(app: FastifyInstance, deps: AppDeps): void {
  const business = new BusinessService(deps);
  const onRequest = requireAuth(deps, { roles: ['PROVIDER'] });
  const r = app.withTypeProvider<ZodTypeProvider>();
  const tags = ['provider'];

  r.get(
    '/providers/me',
    { onRequest, schema: { tags, response: { 200: myBusinessResponse } } },
    (request) => business.viewMine(authOf(request).user),
  );

  r.post(
    '/providers/me',
    {
      onRequest,
      schema: { tags, body: createBusinessBody, response: { 201: myBusinessResponse } },
    },
    async (request, reply) => {
      const created = await business.create(authOf(request).user, request.body);
      return reply.status(201).send(created);
    },
  );

  r.patch(
    '/providers/me',
    {
      onRequest,
      schema: { tags, body: updateBusinessBody, response: { 200: myBusinessResponse } },
    },
    (request) => business.updateMine(authOf(request).user, request.body),
  );
}
