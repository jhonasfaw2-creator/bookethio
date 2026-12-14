import type { FastifyInstance } from 'fastify';
import type { ZodTypeProvider } from 'fastify-type-provider-zod';
import type { AppDeps } from '../../app.js';
import { authOf, requireAuth } from '../../lib/auth/guard.js';
import { BusinessService } from '../providers/business.service.js';
import {
  CustomerService,
  customerDetailResponse,
  customerNoteBody,
  customerPhoneParams,
  customersResponse,
} from './customers.js';
import { ProviderBookingService } from './provider-booking.service.js';
import {
  bookingIdParams,
  providerAppointmentResponse,
  providerAppointmentsResponse,
  providerBookingsQuery,
  providerChangeBody,
  walkInBody,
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

  r.post(
    '/providers/me/walk-ins',
    {
      onRequest,
      schema: { tags, body: walkInBody, response: { 201: providerAppointmentResponse } },
    },
    async (request, reply) => {
      const owner = authOf(request).user;
      const mine = await business.getMine(owner);
      return reply.status(201).send(await appointments.walkIn(owner, mine, request.body));
    },
  );

  const customers = new CustomerService(deps);
  const now = () => deps.now?.() ?? new Date();

  r.get(
    '/providers/me/customers',
    { onRequest, schema: { tags, response: { 200: customersResponse } } },
    async (request) => {
      const mine = await business.getMine(authOf(request).user);
      return { customers: await customers.list(mine, now()) };
    },
  );

  r.get(
    '/providers/me/customers/:phone',
    {
      onRequest,
      schema: { tags, params: customerPhoneParams, response: { 200: customerDetailResponse } },
    },
    async (request) => {
      const mine = await business.getMine(authOf(request).user);
      return customers.detail(mine, request.params.phone, now());
    },
  );

  r.put(
    '/providers/me/customers/:phone/note',
    { onRequest, schema: { tags, params: customerPhoneParams, body: customerNoteBody } },
    async (request, reply) => {
      const mine = await business.getMine(authOf(request).user);
      await customers.setNote(mine, request.params.phone, request.body.note, now());
      return reply.status(204).send();
    },
  );
}
