import type { FastifyInstance } from 'fastify';
import type { ZodTypeProvider } from 'fastify-type-provider-zod';
import type { AppDeps } from '../../app.js';
import { otpSendBody, otpSendResponse } from './schemas.js';
import { AuthService, OTP_COOLDOWN_MS, OTP_TTL_MS } from './service.js';

/**
 * Per-IP limits stay generous: many Ethiopian mobile users share one public IP behind the
 * carrier (CGNAT). The strict limits are per phone, inside AuthService.
 */
const OTP_IP_LIMIT = { rateLimit: { max: 30, timeWindow: '1 minute' } };

export function authRoutes(app: FastifyInstance, deps: AppDeps): void {
  const auth = new AuthService(deps);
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
}
