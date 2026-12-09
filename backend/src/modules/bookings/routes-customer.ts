import type { FastifyInstance } from 'fastify';
import type { ZodTypeProvider } from 'fastify-type-provider-zod';
import type { AppDeps } from '../../app.js';
import { authOf, requireAuth } from '../../lib/auth/guard.js';
import { BookingService } from './booking.service.js';
import { createBookingBody, customerBookingResponse } from './schemas.js';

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
      const created = await bookings.create(authOf(request).user, request.body);
      return reply.status(201).send(created);
    },
  );
}
