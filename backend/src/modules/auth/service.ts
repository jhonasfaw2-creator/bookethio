import { randomUUID } from 'node:crypto';
import { and, asc, desc, eq, gt, isNull, lt, sql } from 'drizzle-orm';
import type { AppDeps } from '../../app.js';
import type { Executor } from '../../db/client.js';
import { otpCodes, refreshTokens, users, type Role, type User } from '../../db/schema.js';
import {
  generateOtp,
  hashOtp,
  hashToken,
  newRefreshToken,
  otpMatches,
} from '../../lib/auth/crypto.js';
import { signAccessToken, ttlToMs } from '../../lib/auth/jwt.js';
import { AppError, badRequest, forbidden, unauthorized } from '../../lib/errors.js';
import { normalizeEthiopianPhone } from '../../lib/phone.js';
import type { AuthResponse, CompleteProfileBody } from './schemas.js';

export const OTP_TTL_MS = 5 * 60_000;
export const OTP_COOLDOWN_MS = 30_000;
export const OTP_MAX_PER_HOUR = 5;
export const OTP_MAX_ATTEMPTS = 5;
const HOUR_MS = 60 * 60_000;

/** Rejects anything that isn't an Ethiopian mobile number; returns it in E.164. */
export function requirePhone(raw: string): string {
  const phone = normalizeEthiopianPhone(raw);
  if (!phone) {
    throw badRequest('VALIDATION_ERROR', 'Validation failed', {
      phone: 'Enter a valid Ethiopian mobile number',
    });
  }
  return phone;
}

const otpError = (code: string, message: string) => new AppError(400, code, message);

const secondsUntil = (ms: number) => Math.max(1, Math.ceil(ms / 1000));

/** Login rules. No HTTP here, so every rule is testable on its own. */
export class AuthService {
  constructor(private readonly deps: AppDeps) {}

  private now(): Date {
    return this.deps.now?.() ?? new Date();
  }

  async sendOtp(rawPhone: string): Promise<{ delivery: 'mock' | 'sms' }> {
    const phone = requirePhone(rawPhone);
    // The store reviewers' number gets its fixed code and no SMS (config.storeReview).
    const reviewCode =
      this.deps.config.storeReview?.phone === phone ? this.deps.config.storeReview.code : null;
    const forReviewer = reviewCode !== null;
    const code = reviewCode ?? generateOtp();
    const now = this.now();

    const codeId = await this.deps.db.transaction(async (tx) => {
      // One request per phone at a time, so two quick taps can't both pass the cooldown check.
      await tx.execute(sql`select pg_advisory_xact_lock(hashtext(${phone}))`);

      const lastHour = await tx
        .select({ createdAt: otpCodes.createdAt })
        .from(otpCodes)
        .where(
          and(eq(otpCodes.phone, phone), gt(otpCodes.createdAt, new Date(now.getTime() - HOUR_MS))),
        )
        .orderBy(asc(otpCodes.createdAt));

      const latest = lastHour.at(-1);
      if (latest) {
        const sinceLatest = now.getTime() - latest.createdAt.getTime();
        if (sinceLatest < OTP_COOLDOWN_MS) {
          throw new AppError(
            429,
            'OTP_COOLDOWN',
            'Please wait a moment before asking for a new code.',
            {
              retryAfterSeconds: secondsUntil(OTP_COOLDOWN_MS - sinceLatest),
            },
          );
        }
      }
      const oldest = lastHour[0];
      if (oldest && lastHour.length >= OTP_MAX_PER_HOUR) {
        throw new AppError(
          429,
          'OTP_RATE_LIMITED',
          'Too many codes requested. Please try again later.',
          {
            retryAfterSeconds: secondsUntil(oldest.createdAt.getTime() + HOUR_MS - now.getTime()),
          },
        );
      }

      // Only the newest code works.
      await tx
        .update(otpCodes)
        .set({ consumedAt: now })
        .where(and(eq(otpCodes.phone, phone), isNull(otpCodes.consumedAt)));
      const [row] = await tx
        .insert(otpCodes)
        .values({
          phone,
          codeHash: hashOtp(this.deps.config.jwtSecret, phone, code),
          expiresAt: new Date(now.getTime() + OTP_TTL_MS),
          createdAt: now,
        })
        .returning({ id: otpCodes.id });
      return row?.id;
    });

    if (forReviewer) return { delivery: this.deps.sms.kind };
    try {
      await this.deps.sms.sendOtp(phone, code);
    } catch (err) {
      // No code reached the phone: forget it, so neither the cooldown nor the hourly limit
      // holds the person back from trying again at once.
      if (codeId) await this.deps.db.delete(otpCodes).where(eq(otpCodes.id, codeId));
      const failure = new AppError(
        502,
        'SMS_UNAVAILABLE',
        "We couldn't send your code right now. Please try again.",
      );
      failure.cause = err; // logged by the error handler; never shown to the person
      throw failure;
    }
    return { delivery: this.deps.sms.kind };
  }

  async verifyOtp(rawPhone: string, code: string): Promise<AuthResponse> {
    const phone = requirePhone(rawPhone);
    const now = this.now();
    const { db, config } = this.deps;

    const [otp] = await db
      .select()
      .from(otpCodes)
      .where(and(eq(otpCodes.phone, phone), isNull(otpCodes.consumedAt)))
      .orderBy(desc(otpCodes.createdAt))
      .limit(1);
    if (!otp) throw otpError('OTP_NONE', 'No active code. Tap "Resend" to get a new one.');
    if (otp.expiresAt.getTime() <= now.getTime()) {
      throw otpError('OTP_EXPIRED', 'This code has expired. Tap "Resend" to get a new one.');
    }

    // Count the try atomically: racing requests can never get more than 5 real comparisons.
    const [counted] = await db
      .update(otpCodes)
      .set({ attempts: sql`${otpCodes.attempts} + 1` })
      .where(and(eq(otpCodes.id, otp.id), lt(otpCodes.attempts, OTP_MAX_ATTEMPTS)))
      .returning({ attempts: otpCodes.attempts });
    if (!counted) {
      throw otpError('OTP_MAX_ATTEMPTS', 'Too many wrong tries. Tap "Resend" to get a new code.');
    }

    if (!otpMatches(config.jwtSecret, phone, code, otp.codeHash)) {
      throw otpError('OTP_INVALID', "That code doesn't match. Please check and try again.");
    }

    // Use the code exactly once, even if two requests arrive together.
    const [consumed] = await db
      .update(otpCodes)
      .set({ consumedAt: now })
      .where(and(eq(otpCodes.id, otp.id), isNull(otpCodes.consumedAt)))
      .returning({ id: otpCodes.id });
    if (!consumed) throw otpError('OTP_NONE', 'This code was already used.');

    await db.insert(users).values({ phone, createdAt: now, updatedAt: now }).onConflictDoNothing();
    const [user] = await db.select().from(users).where(eq(users.phone, phone));
    if (!user) throw new Error('user upsert failed');
    if (!user.isActive) throw forbidden('ACCOUNT_DISABLED', 'This account has been disabled.');

    return this.issueSession(user);
  }

  /**
   * The app calls this after every login, for returning users too, so the stored role wins:
   * a new user chooses Customer or Provider, a customer may upgrade to Provider, and everyone
   * else keeps their role whatever they tapped. Nobody can choose Admin.
   */
  async completeProfile(
    user: User,
    sessionId: string,
    body: CompleteProfileBody,
  ): Promise<AuthResponse> {
    if (requirePhone(body.phone) !== user.phone) {
      throw forbidden('PHONE_MISMATCH', 'This phone number does not match your account.');
    }
    if (user.role === null && body.accountType === 'ADMIN') {
      throw forbidden('ROLE_NOT_ALLOWED', 'That account type is not available.');
    }
    const role: Role =
      user.role === null
        ? body.accountType
        : user.role === 'CUSTOMER' && body.accountType === 'PROVIDER'
          ? 'PROVIDER'
          : user.role;

    const now = this.now();
    return this.deps.db.transaction(async (tx) => {
      // The session must still be alive: an access token from a logged-out or stolen session
      // must not be able to mint a fresh refresh token.
      const live = await tx
        .select({ id: refreshTokens.id })
        .from(refreshTokens)
        .where(
          and(
            eq(refreshTokens.familyId, sessionId),
            eq(refreshTokens.userId, user.id),
            isNull(refreshTokens.revokedAt),
            gt(refreshTokens.expiresAt, now),
          ),
        )
        .for('update');
      if (live.length === 0) throw unauthorized('TOKEN_REVOKED', 'Please sign in again.');

      const [updated] = await tx
        .update(users)
        .set({
          role,
          name: body.name,
          updatedAt: now,
        })
        .where(eq(users.id, user.id))
        .returning();
      if (!updated) throw new Error('profile update failed');

      // Replace the session the app is using; don't leave the old refresh token behind.
      await revokeFamily(tx, sessionId, now);
      return (await this.createSession(tx, updated, sessionId)).response;
    });
  }

  /** New access token + refresh token. Same family when rotating, new family on login. */
  async issueSession(user: User, opts: { familyId?: string } = {}): Promise<AuthResponse> {
    return (await this.createSession(this.deps.db, user, opts.familyId ?? randomUUID())).response;
  }

  private async createSession(
    exec: Executor,
    user: User,
    familyId: string,
  ): Promise<{ response: AuthResponse; tokenId: string }> {
    const { config } = this.deps;
    const now = this.now();
    const accessToken = await signAccessToken(
      config.jwtSecret,
      config.accessTokenTtl,
      {
        userId: user.id,
        role: user.role,
        tokenVersion: user.tokenVersion,
        scope: user.role ? 'full' : 'onboarding',
        sessionId: familyId,
      },
      now,
    );
    const refreshToken = newRefreshToken();
    const [row] = await exec
      .insert(refreshTokens)
      .values({
        userId: user.id,
        tokenHash: hashToken(refreshToken),
        familyId,
        expiresAt: new Date(now.getTime() + ttlToMs(config.refreshTokenTtl)),
        createdAt: now,
      })
      .returning({ id: refreshTokens.id });
    if (!row) throw new Error('session insert failed');
    return {
      response: { user: toApiUser(user), tokens: { accessToken, refreshToken } },
      tokenId: row.id,
    };
  }

  /**
   * Rotates a refresh token: each one works once. Presenting one that was already used means
   * it was copied, so the whole session is revoked: the thief's copy and the real user's.
   */
  async refresh(refreshToken: string): Promise<AuthResponse> {
    const now = this.now();
    const outcome = await this.deps.db.transaction(async (tx) => {
      const [row] = await tx
        .select()
        .from(refreshTokens)
        .where(eq(refreshTokens.tokenHash, hashToken(refreshToken)))
        .for('update');
      if (!row) return { kind: 'invalid' } as const;
      if (row.revokedAt) {
        await revokeFamily(tx, row.familyId, now);
        return { kind: 'reused' } as const;
      }
      if (row.expiresAt.getTime() <= now.getTime()) return { kind: 'expired' } as const;

      const [user] = await tx.select().from(users).where(eq(users.id, row.userId));
      if (!user?.isActive) return { kind: 'disabled' } as const;

      const next = await this.createSession(tx, user, row.familyId);
      await tx
        .update(refreshTokens)
        .set({ revokedAt: now, replacedBy: next.tokenId })
        .where(eq(refreshTokens.id, row.id));
      return { kind: 'ok', response: next.response } as const;
    });

    switch (outcome.kind) {
      case 'ok':
        return outcome.response;
      case 'reused':
        throw unauthorized('REFRESH_REUSED', 'Please sign in again.');
      case 'expired':
        throw unauthorized('REFRESH_EXPIRED', 'Your session has expired. Please sign in again.');
      case 'disabled':
        throw forbidden('ACCOUNT_DISABLED', 'This account has been disabled.');
      case 'invalid':
        throw unauthorized('REFRESH_INVALID', 'Please sign in again.');
    }
  }

  /** Ends the session the token belongs to. Says nothing about whether it existed. */
  async logout(refreshToken: string): Promise<void> {
    const [row] = await this.deps.db
      .select({ familyId: refreshTokens.familyId })
      .from(refreshTokens)
      .where(eq(refreshTokens.tokenHash, hashToken(refreshToken)));
    if (row) await revokeFamily(this.deps.db, row.familyId, this.now());
  }
}

async function revokeFamily(exec: Executor, familyId: string, now: Date): Promise<void> {
  await exec
    .update(refreshTokens)
    .set({ revokedAt: now })
    .where(and(eq(refreshTokens.familyId, familyId), isNull(refreshTokens.revokedAt)));
}

/**
 * The app reads `role` with `as String`, so it must never be null. A user who hasn't chosen yet
 * is sent as CUSTOMER with isNewUser: true; the app then shows the account-type screen.
 */
export function toApiUser(user: User): AuthResponse['user'] {
  return {
    id: user.id,
    phone: user.phone,
    role: user.role ?? 'CUSTOMER',
    name: user.name,
    photoUrl: user.photoUrl,
    isNewUser: user.role === null,
  };
}
