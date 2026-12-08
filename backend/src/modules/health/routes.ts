import type { FastifyInstance } from 'fastify';
import { pingDb, type Db } from '../../db/client.js';

/** Liveness (`/health`) and readiness (`/health/ready`) for hosting platforms. */
export function healthRoutes(app: FastifyInstance, db: Db): void {
  app.get('/health', { config: { rateLimit: false } }, () => ({ status: 'ok' }));

  app.get('/health/ready', { config: { rateLimit: false } }, async (_request, reply) => {
    if (await pingDb(db)) return { status: 'ok', db: 'ok' };
    return reply.status(503).send({ error: 'Database unavailable', code: 'DB_UNAVAILABLE' });
  });
}
