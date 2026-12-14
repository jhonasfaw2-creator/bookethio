import type { FastifyInstance } from 'fastify';
import type { ZodTypeProvider } from 'fastify-type-provider-zod';
import type { AppDeps } from '../../app.js';
import { authOf, requireAuth } from '../../lib/auth/guard.js';
import { BusinessService } from '../providers/business.service.js';
import {
  QueueService,
  businessLineResponse,
  entryParams,
  joinBody,
  myPlace,
  myPlacesResponse,
  openBody,
  providerParams,
  queueView,
} from './service.js';

export function queueRoutes(app: FastifyInstance, deps: AppDeps): void {
  const queue = new QueueService(deps);
  const business = new BusinessService(deps);
  const r = app.withTypeProvider<ZodTypeProvider>();
  const tags = ['queue'];
  const signedIn = requireAuth(deps);
  const owner = requireAuth(deps, { roles: ['PROVIDER'] });

  r.get(
    '/providers/:id/queue',
    { schema: { tags, params: providerParams, response: { 200: queueView } } },
    (request) => queue.publicView(request.params.id),
  );
  r.post(
    '/providers/:id/queue',
    {
      onRequest: signedIn,
      schema: { tags, params: providerParams, body: joinBody, response: { 201: myPlace } },
    },
    async (request, reply) =>
      reply
        .status(201)
        .send(await queue.join(authOf(request).user, request.params.id, request.body.serviceId)),
  );
  r.get(
    '/me/queues',
    { onRequest: signedIn, schema: { tags, response: { 200: myPlacesResponse } } },
    async (request) => ({ places: await queue.myPlaces(authOf(request).user) }),
  );
  r.delete(
    '/me/queues/:id',
    { onRequest: signedIn, schema: { tags, params: entryParams } },
    async (request, reply) => {
      await queue.leave(authOf(request).user, request.params.id);
      return reply.status(204).send();
    },
  );

  const mine = async (request: Parameters<typeof authOf>[0]) =>
    business.getMine(authOf(request).user);
  r.get(
    '/providers/me/queue',
    { onRequest: owner, schema: { tags, response: { 200: businessLineResponse } } },
    async (request) => queue.businessLine(await mine(request)),
  );
  r.patch(
    '/providers/me/queue',
    { onRequest: owner, schema: { tags, body: openBody, response: { 200: businessLineResponse } } },
    async (request) => queue.setOpen(await mine(request), request.body.open),
  );
  for (const action of ['call', 'seat', 'skip'] as const) {
    r.post(
      `/providers/me/queue/:id/${action}`,
      {
        onRequest: owner,
        schema: { tags, params: entryParams, response: { 200: businessLineResponse } },
      },
      async (request) => queue[action](await mine(request), request.params.id),
    );
  }
}
