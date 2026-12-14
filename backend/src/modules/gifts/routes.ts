import type { FastifyInstance } from 'fastify';
import type { ZodTypeProvider } from 'fastify-type-provider-zod';
import { z } from 'zod';
import type { AppDeps } from '../../app.js';
import { authOf, requireAuth } from '../../lib/auth/guard.js';
import type { PaymentGatewayName } from '../../db/schema.js';
import { PaymentService } from '../payments/service.js';
import { BusinessService } from '../providers/business.service.js';
import {
  GiftService,
  businessGiftView,
  buyGiftBody,
  codeParams,
  giftView,
  redeemBody,
} from './service.js';

export function giftRoutes(app: FastifyInstance, deps: AppDeps): void {
  const gifts = new GiftService(deps);
  const payments = new PaymentService(deps, app.log);
  const business = new BusinessService(deps);
  const r = app.withTypeProvider<ZodTypeProvider>();
  const tags = ['gifts'];
  const signedIn = requireAuth(deps);
  const owner = requireAuth(deps, { roles: ['PROVIDER'] });

  r.post(
    '/gifts',
    {
      onRequest: signedIn,
      schema: {
        tags,
        body: buyGiftBody,
        response: {
          201: z.object({
            giftId: z.string(),
            checkoutUrl: z.string(),
            amountETB: z.number(),
          }),
        },
      },
    },
    async (request, reply) => {
      const buyer = authOf(request).user;
      const { gift, business: place } = await gifts.create(buyer, request.body);
      const checkout = await payments.startGiftCheckout(
        buyer,
        gift,
        place,
        request.body.method.toUpperCase() as PaymentGatewayName,
      );
      return reply.status(201).send({
        giftId: gift.id,
        checkoutUrl: checkout.checkoutUrl,
        amountETB: checkout.amountETB,
      });
    },
  );

  r.post(
    '/gifts/:id/payment/check',
    {
      onRequest: signedIn,
      schema: { tags, params: z.object({ id: z.string() }), response: { 200: giftView } },
    },
    async (request) => {
      const buyer = authOf(request).user;
      const gift = await gifts.get(request.params.id, buyer);
      await payments.checkGift(gift.id);
      const view = (await gifts.mine(buyer)).find((g) => g.id === gift.id);
      if (!view) throw new Error('gift vanished');
      return view;
    },
  );

  r.get(
    '/me/gifts',
    {
      onRequest: signedIn,
      schema: { tags, response: { 200: z.object({ gifts: z.array(giftView) }) } },
    },
    async (request) => ({ gifts: await gifts.mine(authOf(request).user) }),
  );

  r.get(
    '/providers/me/gifts/:code',
    { onRequest: owner, schema: { tags, params: codeParams, response: { 200: businessGiftView } } },
    async (request) =>
      gifts.lookup(await business.getMine(authOf(request).user), request.params.code),
  );
  r.post(
    '/providers/me/gifts/:code/redeem',
    {
      onRequest: owner,
      schema: { tags, params: codeParams, body: redeemBody, response: { 200: businessGiftView } },
    },
    async (request) =>
      gifts.redeem(
        await business.getMine(authOf(request).user),
        request.params.code,
        request.body.amountETB,
      ),
  );
}
