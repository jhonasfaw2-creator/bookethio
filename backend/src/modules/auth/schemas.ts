import { z } from 'zod';

const phone = z.string().trim().min(1, 'Phone number is required').max(32);

export const otpSendBody = z.object({ phone });

export const otpSendResponse = z.object({
  delivery: z.enum(['mock', 'sms']),
  expiresInSeconds: z.number().int(),
  resendInSeconds: z.number().int(),
});
