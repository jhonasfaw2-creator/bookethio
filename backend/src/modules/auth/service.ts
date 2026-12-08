import { and, asc, eq, gt, isNull, sql } from 'drizzle-orm';
import type { AppDeps } from '../../app.js';
import { otpCodes } from '../../db/schema.js';
import { generateOtp, hashOtp } from '../../lib/auth/crypto.js';
import { AppError, badRequest } from '../../lib/errors.js';
import { normalizeEthiopianPhone } from '../../lib/phone.js';

export const OTP_TTL_MS = 5 * 60_000;
export const OTP_COOLDOWN_MS = 30_000;
export const OTP_MAX_PER_HOUR = 5;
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

const secondsUntil = (ms: number) => Math.max(1, Math.ceil(ms / 1000));

/** Login rules. No HTTP here, so every rule is testable on its own. */
export class AuthService {
  constructor(private readonly deps: AppDeps) {}

  private now(): Date {
    return this.deps.now?.() ?? new Date();
  }

  async sendOtp(rawPhone: string): Promise<{ delivery: 'mock' | 'sms' }> {
    const phone = requirePhone(rawPhone);
    const code = generateOtp();
    const now = this.now();

    await this.deps.db.transaction(async (tx) => {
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
      await tx.insert(otpCodes).values({
        phone,
        codeHash: hashOtp(this.deps.config.jwtSecret, phone, code),
        expiresAt: new Date(now.getTime() + OTP_TTL_MS),
        createdAt: now,
      });
    });

    await this.deps.sms.sendOtp(phone, code);
    return { delivery: this.deps.sms.kind };
  }
}
