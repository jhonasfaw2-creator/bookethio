import { z } from 'zod';

const phone = z.string().trim().min(1, 'Phone number is required').max(32);

export const otpSendBody = z.object({ phone });

export const otpSendResponse = z.object({
  delivery: z.enum(['mock', 'sms']),
  expiresInSeconds: z.number().int(),
  resendInSeconds: z.number().int(),
});

export const otpVerifyBody = z.object({
  phone,
  code: z.string().regex(/^\d{6}$/, 'Enter the 6-digit code'),
});

const apiUser = z.object({
  id: z.string(),
  phone: z.string(),
  role: z.enum(['CUSTOMER', 'PROVIDER', 'ADMIN']),
  name: z.string().nullable(),
  photoUrl: z.string().nullable(),
  isNewUser: z.boolean(),
});

/** What AuthSession.fromApi in the app reads. */
export const authResponse = z.object({
  user: apiUser,
  tokens: z.object({ accessToken: z.string(), refreshToken: z.string() }),
});
export type AuthResponse = z.infer<typeof authResponse>;

export const completeProfileBody = z.object({
  phone,
  accountType: z.enum(['CUSTOMER', 'PROVIDER', 'ADMIN']),
  name: z
    .string()
    .trim()
    .min(2, 'Name must be at least 2 characters')
    .max(60, 'Name must be at most 60 characters'),
  /** Real uploads arrive in step 4; until then the app sends placeholders like mock://photo.jpg. */
  photoUrl: z.string().max(500).nullable().optional(),
});
export type CompleteProfileBody = z.infer<typeof completeProfileBody>;

export const refreshTokenBody = z.object({ refreshToken: z.string().min(1).max(200) });
