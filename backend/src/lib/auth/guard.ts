import { eq } from 'drizzle-orm';
import type { FastifyRequest, onRequestAsyncHookHandler } from 'fastify';
import type { AppDeps } from '../../app.js';
import { users, type Role, type User } from '../../db/schema.js';
import { forbidden, unauthorized } from '../errors.js';
import { verifyAccessToken } from './jwt.js';

export interface AuthContext {
  user: User;
  /** The login session (refresh-token family) the request's token belongs to. */
  sessionId: string;
}

declare module 'fastify' {
  interface FastifyRequest {
    auth: AuthContext | null;
  }
}

export interface RequireAuthOptions {
  /** Only these roles may pass. Default: any role. */
  roles?: Role[];
  /** Let users who haven't chosen a role yet through (only complete-profile needs this). */
  allowOnboarding?: boolean;
}

type GuardDeps = Pick<AppDeps, 'db' | 'config' | 'now'>;

/**
 * Protects a route. Attach it as `onRequest`, so a caller without a valid token gets 401 before
 * the body is parsed or validated. Every request re-reads the user, so disabling an account or
 * bumping its token version takes effect immediately, and roles always come from the database,
 * never from the token.
 */
export function requireAuth(
  deps: GuardDeps,
  opts: RequireAuthOptions = {},
): onRequestAsyncHookHandler {
  return async (request: FastifyRequest) => {
    const header = request.headers.authorization;
    const token = header?.startsWith('Bearer ') ? header.slice(7).trim() : '';
    if (!token) throw unauthorized();

    const claims = await verifyAccessToken(
      deps.config.jwtSecret,
      token,
      deps.now?.() ?? new Date(),
    );
    const [user] = await deps.db.select().from(users).where(eq(users.id, claims.userId));
    if (!user) throw unauthorized();
    if (!user.isActive) throw forbidden('ACCOUNT_DISABLED', 'This account has been disabled.');
    if (claims.tokenVersion !== user.tokenVersion) {
      throw unauthorized('TOKEN_REVOKED', 'Please sign in again.');
    }
    if (user.role === null && !opts.allowOnboarding) {
      throw forbidden('PROFILE_INCOMPLETE', 'Please finish setting up your profile.');
    }
    if (opts.roles && (user.role === null || !opts.roles.includes(user.role))) throw forbidden();

    request.auth = { user, sessionId: claims.sessionId };
  };
}

/** The signed-in user on a route protected by requireAuth. */
export function authOf(request: FastifyRequest): AuthContext {
  if (!request.auth) throw unauthorized();
  return request.auth;
}
