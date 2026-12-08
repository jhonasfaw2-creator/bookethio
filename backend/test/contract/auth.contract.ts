import { z } from 'zod';

/**
 * Mirrors what the Flutter app's `AuthSession.fromApi` needs (app/lib/models/auth_models.dart).
 * Written independently of the server's own schemas, so a server change that would break the
 * app fails here.
 */
export const authResponseContract = z.object({
  user: z.object({
    id: z.string().min(1),
    phone: z.string().min(1),
    role: z.enum(['CUSTOMER', 'PROVIDER', 'ADMIN']), // `as String`: never null
    name: z.string().nullable(),
    photoUrl: z.string().nullable(),
    isNewUser: z.boolean(),
  }),
  tokens: z.object({ accessToken: z.string().min(1), refreshToken: z.string().min(1) }),
});
export type AuthResponseContract = z.infer<typeof authResponseContract>;
