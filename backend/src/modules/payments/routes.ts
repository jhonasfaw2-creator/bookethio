import type { FastifyInstance } from 'fastify';
import type { ZodTypeProvider } from 'fastify-type-provider-zod';
import { z } from 'zod';
import type { AppDeps } from '../../app.js';
import { eq } from 'drizzle-orm';
import { bookings as bookingsTable, type PaymentGatewayName } from '../../db/schema.js';
import { authOf, requireAuth } from '../../lib/auth/guard.js';
import { ChapaGateway, chapaSignatureValid, chapaWebhook } from '../../lib/payments/chapa.js';
import { MockGateway } from '../../lib/payments/mock-gateway.js';
import { santimToEtb } from '../../lib/money.js';
import { BookingService } from '../bookings/booking.service.js';
import { bookingIdParams, customerBookingResponse } from '../bookings/schemas.js';
import { payoutRoutes } from './payout.js';
import { checkSentRefunds, gatewayNames, PaymentService } from './service.js';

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
.code{font-size:2rem;font-weight:700;letter-spacing:.15em;color:#222}.pay{background:#914DE6;color:#fff}.fail{background:#f3f4f6;color:#111827}</style></head>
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
    const code =
      done && payment.bookingId
        ? ((
            await deps.db
              .select({ reference: bookingsTable.reference })
              .from(bookingsTable)
              .where(eq(bookingsTable.id, payment.bookingId))
              .limit(1)
          )[0]?.reference ?? null)
        : null;
    return reply
      .type('text/html; charset=utf-8')
      .send(
        done
          ? page(
              'Payment received',
              payment.giftId
                ? '<p>Your gift is on its way. You can go back to the app.</p>'
                : `<p>Your booking is confirmed.${
                    code
                      ? ` Show this code at the business:</p><p class="code">${escapeHtml(code)}</p><p>`
                      : ' '
                  }We'll text you a reminder. To cancel or move it, use the BOTA app with the same phone number.</p>`,
            )
          : page(
              'Payment not finished',
              '<p>Go back to the app, or to the booking page, to try again.</p>',
            ),
      );
  });

  payoutRoutes(app, deps);

  const chapa = deps.payments?.get('CHAPA');
  const chapaConfig = deps.config.payments.chapa;
  if (chapa instanceof ChapaGateway && chapaConfig) {
    chapaWebhookRoutes(app, deps, payments, chapa, chapaConfig.webhookSecret);
  }

  const mock = deps.payments?.get('MOCK');
  if (mock instanceof MockGateway) mockCheckoutRoutes(app, mock);
}

const callbackQuery = z
  .object({
    merchant_reference: z.string().max(40),
    trx_ref: z.string().max(40),
    tx_ref: z.string().max(40),
    chapa_reference: z.string().max(40),
    ref_id: z.string().max(40),
    reference: z.string().max(40),
  })
  .partial();

/**
 * Chapa's webhook (decision 27). The body is checked against `x-chapa-signature` byte for byte,
 * so this scope keeps the raw body. Nothing in the body is trusted beyond the reference: every
 * event is verified with Chapa's API, so duplicates and out-of-order events change nothing.
 */
function chapaWebhookRoutes(
  app: FastifyInstance,
  deps: AppDeps,
  payments: PaymentService,
  chapa: ChapaGateway,
  secret: string,
) {
  void app.register((scope, _opts, done) => {
    scope.removeContentTypeParser(['application/json']);
    scope.addContentTypeParser(
      ['application/json', 'application/x-www-form-urlencoded', 'text/plain'],
      { parseAs: 'buffer', bodyLimit: 64 * 1024 },
      (_request, body, next) => {
        next(null, body);
      },
    );
    const r = scope.withTypeProvider<ZodTypeProvider>();
    const tags = ['payments'];

    r.post('/payments/webhooks/chapa', { schema: { tags, hide: true } }, async (request, reply) => {
      const raw = Buffer.isBuffer(request.body) ? request.body : Buffer.alloc(0);
      if (!chapaSignatureValid(raw, request.headers['x-chapa-signature'], secret)) {
        request.log.warn('chapa webhook with a bad signature');
        return reply.status(401).send({ error: { code: 'BAD_SIGNATURE' } });
      }
      let event;
      try {
        event = chapaWebhook.parse(JSON.parse(raw.toString('utf8')));
      } catch {
        return reply.status(400).send({ error: { code: 'BAD_BODY' } });
      }
      if (event.mode && event.mode !== chapa.mode) {
        request.log.warn({ mode: event.mode }, 'chapa webhook for the other mode, ignored');
        return { received: true };
      }
      const reference = event.merchant_reference ?? event.chapa_reference;
      if (!reference) return { received: true };

      const payment = await payments.checkByReference(reference, 'CHAPA');
      if (payment && event.webhook_type === 'refund') {
        await checkSentRefunds({ ...deps, log: request.log }, new Date(), {
          paymentId: payment.id,
        });
      }
      return { received: true };
    });

    // Where Chapa may call after a payment (callback_url). Only a nudge: the payment it names
    // is asked about through the API, never trusted from the address.
    r.get(
      '/payments/webhooks/chapa',
      { schema: { tags, hide: true, querystring: callbackQuery } },
      async (request) => {
        const q = request.query;
        const reference =
          q.merchant_reference ??
          q.trx_ref ??
          q.tx_ref ??
          q.chapa_reference ??
          q.ref_id ??
          q.reference;
        if (reference) await payments.checkByReference(reference, 'CHAPA');
        return { received: true };
      },
    );
    done();
  });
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
