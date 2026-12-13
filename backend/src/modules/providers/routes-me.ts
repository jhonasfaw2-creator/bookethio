import type { FastifyInstance } from 'fastify';
import type { ZodTypeProvider } from 'fastify-type-provider-zod';
import { z } from 'zod';
import type { AppDeps } from '../../app.js';
import { authOf, requireAuth } from '../../lib/auth/guard.js';
import { badRequest } from '../../lib/errors.js';
import { resolveMapsLink } from '../../lib/maps-link.js';
import { BusinessService } from './business.service.js';
import { EarningsService } from './earnings.service.js';
import { HoursService } from './hours.service.js';
import {
  availabilityBody,
  availabilityResponse,
  createBusinessBody,
  earningsQuery,
  earningsResponse,
  myBusinessResponse,
  myServiceResponse,
  serviceIdParams,
  serviceInput,
  updateBusinessBody,
  updateServiceBody,
} from './schemas.js';
import { ServicesService } from './services.service.js';

/** `/providers/me/*`: the signed-in provider's own business. Registered before `/providers/:id`. */
export function providerMeRoutes(app: FastifyInstance, deps: AppDeps): void {
  const business = new BusinessService(deps);
  const catalog = new ServicesService(deps);
  const hours = new HoursService(deps);
  const earnings = new EarningsService(deps);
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

  // The owner pastes a Google Maps link (or "lat, lng"); the app gets the spot back and saves
  // it with the business (at sign-up the business doesn't exist yet). Signed-in only, and
  // rate-limited, because it fetches Google short links.
  r.post(
    '/maps/spot',
    {
      // Any signed-in person: at sign-up the account isn't a business yet.
      onRequest: requireAuth(deps),
      config: { rateLimit: { max: 20, timeWindow: '1 minute' } },
      schema: {
        tags,
        body: z.object({ mapsLink: z.string().trim().min(3).max(600) }),
        response: { 200: z.object({ lat: z.number(), lng: z.number() }) },
      },
    },
    async (request) => {
      const spot = await resolveMapsLink(request.body.mapsLink, deps.mapsFetch);
      if (!spot) {
        throw badRequest(
          'NOT_A_MAPS_LINK',
          'That link has no spot in it. In Google Maps, open your shop, tap Share, copy the link and paste it here.',
        );
      }
      return spot;
    },
  );

  // ── Services ──
  const mine = async (request: Parameters<typeof authOf>[0]) =>
    business.getMine(authOf(request).user);

  r.get(
    '/providers/me/services',
    {
      onRequest,
      schema: { tags, response: { 200: z.object({ services: z.array(myServiceResponse) }) } },
    },
    async (request) => ({ services: await catalog.list(await mine(request)) }),
  );

  r.post(
    '/providers/me/services',
    { onRequest, schema: { tags, body: serviceInput, response: { 201: myServiceResponse } } },
    async (request, reply) => {
      const created = await catalog.create(await mine(request), request.body);
      return reply.status(201).send(created);
    },
  );

  r.patch(
    '/providers/me/services/:id',
    {
      onRequest,
      schema: {
        tags,
        params: serviceIdParams,
        body: updateServiceBody,
        response: { 200: myServiceResponse },
      },
    },
    async (request) => catalog.update(await mine(request), request.params.id, request.body),
  );

  r.delete(
    '/providers/me/services/:id',
    { onRequest, schema: { tags, params: serviceIdParams } },
    async (request, reply) => {
      await catalog.remove(await mine(request), request.params.id);
      return reply.status(204).send();
    },
  );

  // ── Earnings ──
  r.get(
    '/providers/me/earnings',
    {
      onRequest,
      schema: { tags, querystring: earningsQuery, response: { 200: earningsResponse } },
    },
    async (request) => earnings.summary(await mine(request), request.query),
  );

  // ── Hours ──
  r.get(
    '/providers/me/availability',
    { onRequest, schema: { tags, response: { 200: availabilityResponse } } },
    async (request) => hours.get(await mine(request)),
  );

  r.put(
    '/providers/me/availability',
    {
      onRequest,
      schema: { tags, body: availabilityBody, response: { 200: availabilityResponse } },
    },
    // Echoes text the provider typed (day-off reasons): always JSON, never HTML.
    async (request, reply) =>
      reply.type('application/json').send(await hours.replace(await mine(request), request.body)),
  );
}
