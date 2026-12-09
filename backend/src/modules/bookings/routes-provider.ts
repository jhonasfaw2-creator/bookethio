import type { FastifyInstance } from 'fastify';
import type { ZodTypeProvider } from 'fastify-type-provider-zod';
import type { AppDeps } from '../../app.js';
import { authOf, requireAuth } from '../../lib/auth/guard.js';
import { BusinessService } from '../providers/business.service.js';
import { ProviderBookingService } from './provider-booking.service.js';
import {
  bookingIdParams,
  providerAppointmentResponse,
  providerAppointmentsResponse,
  providerBookingsQuery,
  providerChangeBody,
} from './schemas.js';

/** `/providers/me/bookings*`: the signed-in provider's appointments. */
export function providerBookingRoutes(app: FastifyInstance, deps: AppDeps): void {
  const business = new BusinessService(deps);
  const appointments = new ProviderBookingService(deps);
  const onRequest = requireAuth(deps, { roles: ['PROVIDER'] });
  const r = app.withTypeProvider<ZodTypeProvider>();
  const tags = ['provider'];

  r.get(
    '/providers/me/bookings',
    {
      onRequest,
      schema: {
        tags,
        querystring: providerBookingsQuery,
        response: { 200: providerAppointmentsResponse },
      },
    },
    async (request) => {
      const mine = await business.getMine(authOf(request).user);
      return { bookings: await appointments.list(mine, request.query) };
    },
  );

  r.patch(
    '/providers/me/bookings/:id',
    {
      onRequest,
      schema: {
        tags,
        params: bookingIdParams,
        body: providerChangeBody,
        response: { 200: providerAppointmentResponse },
      },
    },
    (request) => appointments.change(authOf(request).user, request.params.id, request.body),
  );
}
