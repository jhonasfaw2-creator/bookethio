import type { FastifyInstance } from 'fastify';
import type { ZodTypeProvider } from 'fastify-type-provider-zod';
import type { AppDeps } from '../../app.js';
import { authOf, requireAuth } from '../../lib/auth/guard.js';
import { readIdempotencyKey } from '../../lib/idempotency.js';
import { openDispute } from '../payments/disputes.js';
import { BookingService } from './booking.service.js';
import {
  bookingIdParams,
  changeMyBookingBody,
  createBookingBody,
  customerBookingResponse,
  customerBookingsResponse,
  disputeBody,
} from './schemas.js';

/** `/bookings` and `/me/bookings*`: a signed-in customer's own bookings. */
export function customerBookingRoutes(app: FastifyInstance, deps: AppDeps): void {
  const bookings = new BookingService(deps);
  const onRequest = requireAuth(deps, { roles: ['CUSTOMER', 'PROVIDER'] });
  const r = app.withTypeProvider<ZodTypeProvider>();
  const tags = ['bookings'];

  r.post(
    '/bookings',
    {
      onRequest,
      schema: { tags, body: createBookingBody, response: { 201: customerBookingResponse } },
    },
    async (request, reply) => {
      const key = readIdempotencyKey(request.headers);
      const { booking, replayed } = await bookings.create(authOf(request).user, request.body, key);
      if (replayed) void reply.header('idempotent-replayed', 'true');
      return reply.status(201).send(booking);
    },
  );

  r.get(
    '/me/bookings',
    { onRequest, schema: { tags, response: { 200: customerBookingsResponse } } },
    async (request) => ({ bookings: await bookings.listMine(authOf(request).user) }),
  );

  r.patch(
    '/me/bookings/:id',
    {
      onRequest,
      schema: {
        tags,
        params: bookingIdParams,
        body: changeMyBookingBody,
        response: { 200: customerBookingResponse },
      },
    },
    (request) => bookings.changeMine(authOf(request).user, request.params.id, request.body),
  );

  r.post(
    '/me/bookings/:id/dispute',
    {
      onRequest,
      schema: {
        tags,
        params: bookingIdParams,
        body: disputeBody,
        response: { 200: customerBookingResponse },
      },
    },
    async (request) => {
      const { user } = authOf(request);
      await openDispute(deps, user, request.params.id, request.body.reason);
      return bookings.getMine(user, request.params.id);
    },
  );
}
