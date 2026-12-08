import { errors, jwtVerify, SignJWT } from 'jose';
import type { Role } from '../../db/schema.js';
import { unauthorized } from '../errors.js';

export type TokenScope = 'full' | 'onboarding';

export interface AccessClaims {
  userId: string;
  /** Null until the user chooses Customer or Provider. */
  role: Role | null;
  tokenVersion: number;
  scope: TokenScope;
  /** The login session (refresh-token family) this token belongs to. */
  sessionId: string;
}

const ISSUER = 'bookethio';
const AUDIENCE = 'bookethio-app';
const UNITS: Record<string, number> = { s: 1000, m: 60_000, h: 3_600_000, d: 86_400_000 };

/** '30d' | '12h' | '15m' | '60s' → milliseconds. */
export function ttlToMs(ttl: string): number {
  const match = /^(\d+)([smhd])$/.exec(ttl);
  const unit = match?.[2] ? UNITS[match[2]] : undefined;
  if (!match?.[1] || unit === undefined) throw new Error(`Invalid duration: ${ttl}`);
  return Number(match[1]) * unit;
}

const key = (secret: string) => new TextEncoder().encode(secret);

export async function signAccessToken(
  secret: string,
  ttl: string,
  claims: AccessClaims,
  now: Date,
): Promise<string> {
  const iat = Math.floor(now.getTime() / 1000);
  return new SignJWT({
    role: claims.role,
    tv: claims.tokenVersion,
    scope: claims.scope,
    sid: claims.sessionId,
  })
    .setProtectedHeader({ alg: 'HS256' })
    .setSubject(claims.userId)
    .setIssuer(ISSUER)
    .setAudience(AUDIENCE)
    .setIssuedAt(iat)
    .setExpirationTime(iat + Math.floor(ttlToMs(ttl) / 1000))
    .sign(key(secret));
}

export async function verifyAccessToken(
  secret: string,
  token: string,
  now: Date,
): Promise<AccessClaims> {
  try {
    const { payload } = await jwtVerify(token, key(secret), {
      issuer: ISSUER,
      audience: AUDIENCE,
      algorithms: ['HS256'],
      currentDate: now,
    });
    const { sub, role, tv, scope, sid } = payload;
    if (
      typeof sub !== 'string' ||
      typeof tv !== 'number' ||
      typeof sid !== 'string' ||
      (scope !== 'full' && scope !== 'onboarding') ||
      !(role === null || role === 'CUSTOMER' || role === 'PROVIDER' || role === 'ADMIN')
    ) {
      throw unauthorized();
    }
    return { userId: sub, role, tokenVersion: tv, scope, sessionId: sid };
  } catch (err) {
    if (err instanceof errors.JWTExpired) {
      throw unauthorized('TOKEN_EXPIRED', 'Your session has expired. Please sign in again.');
    }
    throw unauthorized();
  }
}
