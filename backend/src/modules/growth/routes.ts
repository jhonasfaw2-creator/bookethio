import type { FastifyInstance } from 'fastify';
import type { ZodTypeProvider } from 'fastify-type-provider-zod';
import { z } from 'zod';
import type { AppDeps } from '../../app.js';
import { authOf, requireAuth } from '../../lib/auth/guard.js';
import { normalizeEthiopianPhone } from '../../lib/phone.js';
import { AppError } from '../../lib/errors.js';
import { BusinessService } from '../providers/business.service.js';
import {
  GrowthService,
  homeOffer,
  loyaltyView,
  offerBody,
  offerIdParams,
  offerView,
} from './service.js';

export function growthRoutes(app: FastifyInstance, deps: AppDeps): void {
  const growth = new GrowthService(deps);
  const business = new BusinessService(deps);
  const r = app.withTypeProvider<ZodTypeProvider>();
  const tags = ['growth'];
  const owner = requireAuth(deps, { roles: ['PROVIDER'] });
  const mine = async (request: Parameters<typeof authOf>[0]) =>
    business.getMine(authOf(request).user);
  const offersResponse = z.object({ offers: z.array(offerView) });

  r.get(
    '/offers',
    { schema: { tags, response: { 200: z.object({ offers: z.array(homeOffer) }) } } },
    async () => ({ offers: await growth.homeOffers() }),
  );

  r.get(
    '/me/loyalty/:businessId',
    {
      onRequest: requireAuth(deps),
      schema: {
        tags,
        params: z.object({ businessId: z.string() }),
        response: { 200: z.object({ loyalty: loyaltyView.nullable() }) },
      },
    },
    async (request) => ({
      loyalty: await growth.myLoyalty(authOf(request).user, request.params.businessId),
    }),
  );

  r.get(
    '/providers/me/offers',
    { onRequest: owner, schema: { tags, response: { 200: offersResponse } } },
    async (request) => ({ offers: await growth.activeOffers((await mine(request)).id) }),
  );
  r.post(
    '/providers/me/offers',
    { onRequest: owner, schema: { tags, body: offerBody, response: { 200: offersResponse } } },
    async (request) => ({ offers: await growth.addOffer(await mine(request), request.body) }),
  );
  r.delete(
    '/providers/me/offers/:id',
    {
      onRequest: owner,
      schema: { tags, params: offerIdParams, response: { 200: offersResponse } },
    },
    async (request) => ({
      offers: await growth.removeOffer(await mine(request), request.params.id),
    }),
  );

  r.post(
    '/providers/me/customers/:phone/reward',
    {
      onRequest: owner,
      schema: {
        tags,
        params: z.object({ phone: z.string().max(20) }),
        response: { 200: loyaltyView },
      },
    },
    async (request) => {
      const phone = normalizeEthiopianPhone(request.params.phone);
      if (!phone) throw new AppError(404, 'CUSTOMER_NOT_FOUND', 'Customer not found');
      return growth.redeem(await mine(request), phone);
    },
  );
}
