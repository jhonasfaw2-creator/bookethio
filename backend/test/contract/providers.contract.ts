import { z } from 'zod';

/**
 * Mirror what the Flutter app's parsers read (app/lib/models/*.dart). Written independently of
 * the server's own schemas, so a server change that would break the app fails here.
 */

/** `CategoryModel.fromApi`: `name` is read `as String`. */
export const categoriesContract = z.object({
  categories: z.array(
    z.object({
      id: z.string().min(1),
      name: z.string().min(1),
      nameAm: z.string(),
      iconName: z.string(),
    }),
  ),
});
