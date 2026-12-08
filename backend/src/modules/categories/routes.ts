import type { FastifyInstance } from 'fastify';
import type { ZodTypeProvider } from 'fastify-type-provider-zod';
import { z } from 'zod';
import type { AppDeps } from '../../app.js';
import { listActiveCategories } from './service.js';

const categoriesResponse = z.object({
  categories: z.array(
    z.object({ id: z.string(), name: z.string(), nameAm: z.string(), iconName: z.string() }),
  ),
});

export function categoryRoutes(app: FastifyInstance, deps: AppDeps): void {
  app
    .withTypeProvider<ZodTypeProvider>()
    .get(
      '/categories',
      { schema: { tags: ['categories'], response: { 200: categoriesResponse } } },
      async () => {
        const rows = await listActiveCategories(deps.db);
        return {
          categories: rows.map(({ id, name, nameAm, iconName }) => ({
            id,
            name,
            nameAm,
            iconName,
          })),
        };
      },
    );
}
