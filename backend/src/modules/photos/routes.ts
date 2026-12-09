import type { FastifyInstance } from 'fastify';
import type { ZodTypeProvider } from 'fastify-type-provider-zod';
import { z } from 'zod';
import type { AppDeps } from '../../app.js';
import { authOf, requireAuth } from '../../lib/auth/guard.js';
import { notFound } from '../../lib/errors.js';
import type { PhotoStore } from '../../lib/photos/store.js';
import { PhotoService, readUpload } from './service.js';

const keyParams = z.object({ key: z.string() });
const ONE_YEAR_S = 365 * 24 * 60 * 60;

/** Photo uploads (multipart, one file named "file") and serving stored photos. */
export function photoRoutes(app: FastifyInstance, deps: AppDeps, store: PhotoStore): void {
  const photos = new PhotoService(deps, store);
  const r = app.withTypeProvider<ZodTypeProvider>();
  const tags = ['photos'];
  const signedIn = requireAuth(deps, { allowOnboarding: true });
  const provider = requireAuth(deps, { roles: ['PROVIDER'] });

  r.get('/uploads/:key', { schema: { tags, params: keyParams } }, async (request, reply) => {
    const bytes = await store.read(request.params.key);
    if (!bytes) throw notFound('Photo not found');
    // Names are random and never reused, so a photo can be cached for good.
    return reply
      .header('content-type', 'image/webp')
      .header('cache-control', `public, max-age=${String(ONE_YEAR_S)}, immutable`)
      .send(bytes);
  });

  r.put('/me/photo', { onRequest: signedIn, schema: { tags } }, async (request) =>
    photos.setUserPhoto(authOf(request).user, await readUpload(await request.file())),
  );

  r.delete('/me/photo', { onRequest: signedIn, schema: { tags } }, (request) =>
    photos.clearUserPhoto(authOf(request).user),
  );

  r.put('/providers/me/cover', { onRequest: provider, schema: { tags } }, async (request) =>
    photos.setCover(authOf(request).user, await readUpload(await request.file())),
  );

  r.post('/providers/me/gallery', { onRequest: provider, schema: { tags } }, async (request) =>
    photos.addToGallery(authOf(request).user, await readUpload(await request.file())),
  );

  r.delete(
    '/providers/me/gallery/:key',
    { onRequest: provider, schema: { tags, params: keyParams } },
    (request) => photos.removeFromGallery(authOf(request).user, request.params.key),
  );
}
