import type { FastifyInstance } from 'fastify';
import type { ZodTypeProvider } from 'fastify-type-provider-zod';
import type { AppDeps } from '../../app.js';
import { authOf, requireAuth } from '../../lib/auth/guard.js';
import {
  authResponse,
  completeProfileBody,
  otpSendBody,
  otpSendResponse,
  otpVerifyBody,
} from './schemas.js';
import { AuthService, OTP_COOLDOWN_MS, OTP_TTL_MS } from './service.js';

/**
 * Per-IP limits stay generous: many Ethiopian mobile users share one public IP behind the
 * carrier (CGNAT). The strict limits are per phone, inside AuthService.
 */
export function authRoutes(app: FastifyInstance, deps: AppDeps): void {
  const auth = new AuthService(deps);
  const OTP_IP_LIMIT = { rateLimit: { max: deps.otpRateLimitMax ?? 30, timeWindow: '1 minute' } };
  const r = app.withTypeProvider<ZodTypeProvider>();

  r.post(
    '/auth/otp/send',
    {
      config: OTP_IP_LIMIT,
      schema: { tags: ['auth'], body: otpSendBody, response: { 200: otpSendResponse } },
    },
    async (request) => {
      const { delivery } = await auth.sendOtp(request.body.phone);
      return {
        delivery,
        expiresInSeconds: OTP_TTL_MS / 1000,
        resendInSeconds: OTP_COOLDOWN_MS / 1000,
      };
    },
  );

  r.post(
    '/auth/otp/verify',
    {
      config: OTP_IP_LIMIT,
      schema: { tags: ['auth'], body: otpVerifyBody, response: { 200: authResponse } },
    },
    (request) => auth.verifyOtp(request.body.phone, request.body.code),
  );

  r.post(
    '/auth/complete-profile',
    {
      preHandler: requireAuth(deps, { allowOnboarding: true }),
      schema: { tags: ['auth'], body: completeProfileBody, response: { 200: authResponse } },
    },
    (request) => {
      const { user, sessionId } = authOf(request);
      return auth.completeProfile(user, sessionId, request.body);
    },
  );
}
