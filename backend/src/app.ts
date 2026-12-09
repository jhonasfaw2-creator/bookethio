import { randomUUID } from 'node:crypto';
import compress from '@fastify/compress';
import cors from '@fastify/cors';
import helmet from '@fastify/helmet';
import rateLimit from '@fastify/rate-limit';
import swagger from '@fastify/swagger';
import swaggerUi from '@fastify/swagger-ui';
import Fastify, { type FastifyInstance } from 'fastify';
import {
  jsonSchemaTransform,
  serializerCompiler,
  validatorCompiler,
} from 'fastify-type-provider-zod';
import type { Config } from './config.js';
import type { Db } from './db/client.js';
import { registerErrorHandling } from './lib/error-handler.js';
import { AppError } from './lib/errors.js';
import { loggerOptions } from './lib/logger.js';
import type { SmsSender } from './lib/sms.js';
import { adminRoutes } from './modules/admin/routes.js';
import { legalRoutes } from './modules/legal/routes.js';
import { authRoutes } from './modules/auth/routes.js';
import { customerBookingRoutes } from './modules/bookings/routes-customer.js';
import { reviewRoutes } from './modules/reviews/routes.js';
import { providerBookingRoutes } from './modules/bookings/routes-provider.js';
import { categoryRoutes } from './modules/categories/routes.js';
import { providerMeRoutes } from './modules/providers/routes-me.js';
import { providerPublicRoutes } from './modules/providers/routes-public.js';
import { healthRoutes } from './modules/health/routes.js';
import { notificationRoutes } from './modules/notifications/routes.js';

export interface AppDeps {
  config: Config;
  db: Db;
  sms: SmsSender;
  /** Current time. Injected so tests can move the clock. Default: real time. */
  now?: () => Date;
  /** Requests per minute per IP. Default 100. */
  rateLimitMax?: number;
  /** OTP requests per minute per IP. Default 30. */
  otpRateLimitMax?: number;
}

const ONE_MIB = 1_048_576;

export async function buildApp(deps: AppDeps): Promise<FastifyInstance> {
  const { config } = deps;

  const app = Fastify({
    logger: loggerOptions(config),
    bodyLimit: ONE_MIB,
    requestIdHeader: 'x-request-id',
    genReqId: () => randomUUID(),
  });

  app.setValidatorCompiler(validatorCompiler);
  app.setSerializerCompiler(serializerCompiler);
  registerErrorHandling(app);
  app.decorateRequest('auth', null);

  app.addHook('onSend', async (request, reply) => {
    reply.header('x-request-id', request.id);
  });

  await app.register(helmet);
  await app.register(cors, {
    origin: config.corsOrigins.length > 0 ? config.corsOrigins : false,
  });
  await app.register(compress);
  await app.register(rateLimit, {
    max: deps.rateLimitMax ?? 100,
    timeWindow: '1 minute',
    errorResponseBuilder: (_request, context) =>
      new AppError(429, 'RATE_LIMITED', 'Too many requests. Please try again shortly.', {
        retryAfterSeconds: Math.ceil(context.ttl / 1000),
      }),
  });

  // API docs, generated from the route schemas. Never exposed in production.
  if (config.nodeEnv !== 'production') {
    await app.register(swagger, {
      openapi: { info: { title: 'BookEthio API', version: '1.0.0' } },
      transform: jsonSchemaTransform,
    });
    await app.register(swaggerUi, { routePrefix: '/docs', staticCSP: true });
  }

  healthRoutes(app, deps.db);
  authRoutes(app, deps);
  categoryRoutes(app, deps);
  providerMeRoutes(app, deps);
  providerBookingRoutes(app, deps);
  providerPublicRoutes(app, deps);
  notificationRoutes(app, deps);
  customerBookingRoutes(app, deps);
  reviewRoutes(app, deps);
  adminRoutes(app, deps);
  legalRoutes(app);

  return app;
}
