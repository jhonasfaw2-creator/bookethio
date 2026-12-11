import type { FastifyInstance } from 'fastify';
import type { ZodTypeProvider } from 'fastify-type-provider-zod';
import { z } from 'zod';
import type { AppDeps } from '../../app.js';
import type { PaymentGatewayName } from '../../db/schema.js';
import { authOf, requireAuth } from '../../lib/auth/guard.js';
import { MockGateway } from '../../lib/payments/mock-gateway.js';
import { santimToEtb } from '../../lib/money.js';
import { BookingService } from '../bookings/booking.service.js';
import { bookingIdParams, customerBookingResponse } from '../bookings/schemas.js';
import { gatewayNames, PaymentService } from './service.js';

const METHODS = ['chapa', 'telebirr', 'mock'] as const;
const toGateway = (m: (typeof METHODS)[number]) => m.toUpperCase() as PaymentGatewayName;

const payBody = z.object({ method: z.enum(METHODS) });
const checkoutResponse = z.object({
  checkoutUrl: z.string(),
  amountETB: z.number(),
  payBy: z.string(),
});
const methodsResponse = z.object({ methods: z.array(z.enum(METHODS)) });
const refQuery = z.object({ ref: z.string().max(40).optional() });
const refParams = z.object({ reference: z.string().max(40) });

const escapeHtml = (s: string) => s.replace(/[&<>"']/g, (c) => `&#${String(c.charCodeAt(0))};`);

/** A small page a phone's browser shows; the app takes over when the person goes back. */
function page(title: string, body: string): string {
  return `<!doctype html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${escapeHtml(title)}</title>
<style>body{font-family:system-ui,sans-serif;max-width:28rem;margin:3rem auto;padding:0 1.25rem;color:#111827}
h1{font-size:1.5rem}p{color:#4b5563;line-height:1.5}button{font-size:1rem;padding:.8rem 1.2rem;border-radius:.75rem;border:0;margin:.4rem .4rem 0 0;cursor:pointer}
.pay{background:#4f46e5;color:#fff}.fail{background:#f3f4f6;color:#111827}</style></head>
<body><h1>${escapeHtml(title)}</h1>${body}</body></html>`;
}

/** Paying a deposit (decision 25), plus the pages the customer's browser sees. */
export function paymentRoutes(app: FastifyInstance, deps: AppDeps): void {
  const payments = new PaymentService(deps, app.log);
  const bookings = new BookingService(deps);
  const onRequest = requireAuth(deps, { roles: ['CUSTOMER', 'PROVIDER'] });
  const r = app.withTypeProvider<ZodTypeProvider>();
  const tags = ['payments'];

  r.get('/payments/methods', { schema: { tags, response: { 200: methodsResponse } } }, () => ({
    methods: gatewayNames(deps.payments).map((g) => g.toLowerCase() as (typeof METHODS)[number]),
  }));

  r.post(
    '/me/bookings/:id/pay',
    {
      onRequest,
      schema: { tags, params: bookingIdParams, body: payBody, response: { 200: checkoutResponse } },
    },
    (request) =>
      payments.startCheckout(
        authOf(request).user,
        request.params.id,
        toGateway(request.body.method),
      ),
  );

  r.post(
    '/me/bookings/:id/payment/check',
    {
      onRequest,
      schema: { tags, params: bookingIdParams, response: { 200: customerBookingResponse } },
    },
    async (request) => {
      const user = authOf(request).user;
      await payments.checkBooking(user, request.params.id);
      return bookings.getMine(user, request.params.id);
    },
  );

  // Where the payment company sends the browser after paying. Confirms right away when the
  // payment is done (Stripe: fulfil from the landing page too), then sends the person back.
  r.get('/payments/return', { schema: { tags, querystring: refQuery } }, async (request, reply) => {
    const ref = request.query.ref;
    const payment = ref ? await payments.checkByReference(ref) : null;
    const done = payment?.status === 'SUCCEEDED';
    return reply
      .type('text/html; charset=utf-8')
      .send(
        done
          ? page(
              'Payment received',
              '<p>Your booking is confirmed. You can go back to the app.</p>',
            )
          : page(
              'Payment not finished',
              '<p>Go back to the app to try again, or to pay another way.</p>',
            ),
      );
  });

  const mock = deps.payments?.get('MOCK');
  if (mock instanceof MockGateway) mockCheckoutRoutes(app, mock);
}

/** The pretend company's checkout page: development only (decision 26). */
function mockCheckoutRoutes(app: FastifyInstance, mock: MockGateway) {
  const r = app.withTypeProvider<ZodTypeProvider>();
  const tags = ['payments'];
  // The page's buttons are plain HTML forms; they send no fields.
  app.addContentTypeParser(
    'application/x-www-form-urlencoded',
    { parseAs: 'string' },
    (_request, _body, done) => {
      done(null, undefined);
    },
  );

  r.get('/payments/mock/:reference', { schema: { tags, params: refParams } }, (request, reply) => {
    const { reference } = request.params;
    const amount = mock.amountOf(reference);
    if (amount === undefined) {
      return reply.status(404).type('text/html; charset=utf-8').send(page('Not found', ''));
    }
    const ref = escapeHtml(reference);
    return reply.type('text/html; charset=utf-8').send(
      page(
        'Test payment',
        `<p>This is a pretend payment page for testing. No money moves.</p>
<p><strong>ETB ${String(santimToEtb(amount))}</strong></p>
<form method="post" action="/payments/mock/${ref}/pay"><button class="pay">Pay</button></form>
<form method="post" action="/payments/mock/${ref}/fail"><button class="fail">Fail</button></form>`,
      ),
    );
  });

  r.post(
    '/payments/mock/:reference/:outcome',
    {
      schema: {
        tags,
        params: refParams.extend({ outcome: z.enum(['pay', 'fail']) }),
      },
    },
    async (request, reply) => {
      const { reference, outcome } = request.params;
      if (!mock.settle(reference, outcome === 'pay' ? 'SUCCEEDED' : 'FAILED')) {
        return reply.status(404).type('text/html; charset=utf-8').send(page('Not found', ''));
      }
      return reply.redirect(`/payments/return?ref=${encodeURIComponent(reference)}`, 303);
    },
  );
}
