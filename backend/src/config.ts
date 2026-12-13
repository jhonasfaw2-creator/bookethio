import { z } from 'zod';
import { parseServiceAccount, type ServiceAccount } from './lib/push.js';

const LOG_LEVELS = ['fatal', 'error', 'warn', 'info', 'debug', 'trace', 'silent'] as const;

export interface Config {
  nodeEnv: 'development' | 'test' | 'production';
  port: number;
  host: string;
  databaseUrl: string;
  jwtSecret: string;
  /** Access-token lifetime. 30 days until the app can refresh tokens (spec §7). */
  accessTokenTtl: string;
  refreshTokenTtl: string;
  smsProvider: 'mock' | 'afromessage' | 'geezsms';
  /** The chosen SMS company's credentials; undefined for mock. */
  sms:
    | {
        provider: 'afromessage';
        token: string;
        sender: string | undefined;
        identifierId: string | undefined;
      }
    | { provider: 'geezsms'; token: string; shortcodeId: string | undefined }
    | undefined;
  /**
   * A sign-in for the App Store and Google Play reviewers, who can't receive Ethiopian SMS:
   * this one number always gets this code, and no SMS is sent. Unset: off.
   */
  storeReview: { phone: string; code: string } | undefined;
  logLevel: (typeof LOG_LEVELS)[number];
  /**
   * How many proxies sit in front of the server (the HTTPS proxy when hosted). With 0 the
   * server sees the proxy's address for everyone, so per-address limits would lump every
   * user together. Fastify: fastify.dev/docs/latest/Reference/Server/#trustproxy
   */
  trustProxy: number;
  corsOrigins: string[];
  sentryDsn: string | undefined;
  /** Folder where uploaded photos are kept, until hosting picks cloud storage. */
  uploadDir: string;
  /** Firebase service account for push notifications; undefined turns push off. */
  fcmServiceAccount: ServiceAccount | undefined;
  /** Android App Links: the app's package and its signing certificates' SHA-256 fingerprints. */
  androidApp: { packageName: string; certFingerprints: string[] };
  payments: {
    /** The pretend payment company, for development only (decision 26). */
    mock: boolean;
    /** This server's address as browsers and payment companies reach it, without a trailing /. */
    publicBaseUrl: string | undefined;
    /** BOTA's share of every deposit, in whole percent (decision 24). */
    platformFeePercent: number;
    /** How long a time is held while the customer pays (decision 25). */
    holdMinutes: number;
    /** Chapa API v2 (decision 27); undefined turns it off. */
    chapa: { secretKey: string; webhookSecret: string } | undefined;
  };
}

/** Thrown when environment variables are missing or invalid. Lists every problem. */
export class ConfigError extends Error {
  readonly issues: string[];

  constructor(issues: string[]) {
    super(`Invalid configuration:\n${issues.map((issue) => `- ${issue}`).join('\n')}`);
    this.name = 'ConfigError';
    this.issues = issues;
  }
}

const envSchema = z
  .object({
    NODE_ENV: z.enum(['development', 'test', 'production']).default('development'),
    PORT: z.coerce.number().int().min(1).max(65535).default(3000),
    HOST: z.string().min(1).default('0.0.0.0'),
    DATABASE_URL: z
      .string({ error: 'is required' })
      .regex(/^postgres(ql)?:\/\//, 'must start with postgres:// or postgresql://'),
    JWT_SECRET: z.string({ error: 'is required' }).min(32, 'must be at least 32 characters'),
    ACCESS_TOKEN_TTL: z.string().min(1).default('30d'),
    REFRESH_TOKEN_TTL: z.string().min(1).default('60d'),
    SMS_PROVIDER: z.enum(['mock', 'afromessage', 'geezsms']).default('mock'),
    STORE_REVIEW_PHONE: z
      .string()
      .regex(/^\+2519\d{8}$/, 'must look like +2519XXXXXXXX')
      .optional()
      .or(z.literal('').transform(() => undefined)),
    STORE_REVIEW_CODE: z
      .string()
      .regex(/^\d{6}$/, 'must be 6 digits')
      .refine((c) => !/^(\d)\1{5}$/.test(c) && c !== '123456', 'pick a code that is hard to guess')
      .optional()
      .or(z.literal('').transform(() => undefined)),
    AFROMESSAGE_TOKEN: z.string().optional(),
    /** The sender name AfroMessage verified for BOTA. */
    AFROMESSAGE_SENDER: z
      .string()
      .optional()
      .or(z.literal('').transform(() => undefined)),
    AFROMESSAGE_IDENTIFIER_ID: z
      .string()
      .optional()
      .or(z.literal('').transform(() => undefined)),
    GEEZSMS_TOKEN: z.string().optional(),
    GEEZSMS_SHORTCODE_ID: z
      .string()
      .optional()
      .or(z.literal('').transform(() => undefined)),
    LOG_LEVEL: z.enum(LOG_LEVELS).default('info'),
    CORS_ORIGINS: z.string().optional(),
    TRUST_PROXY: z.coerce.number().int().min(0).max(5).default(0),
    SENTRY_DSN: z.string().optional(),
    UPLOAD_DIR: z.string().min(1).default('uploads'),
    FCM_SERVICE_ACCOUNT: z.string().optional(),
    ANDROID_PACKAGE_NAME: z
      .string()
      .regex(/^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$/, 'must be an Android package name')
      .default('com.example.ethio_booking'),
    /** Comma-separated SHA-256 signing-certificate fingerprints (AB:CD:…), for App Links. */
    ANDROID_CERT_SHA256: z
      .string()
      .default('')
      .transform((v) =>
        v
          .split(',')
          .map((f) => f.trim().toUpperCase())
          .filter(Boolean),
      )
      .refine(
        (list) => list.every((f) => /^([0-9A-F]{2}:){31}[0-9A-F]{2}$/.test(f)),
        'each must be a SHA-256 fingerprint like AB:CD:…',
      ),
    PAYMENTS_MOCK: z
      .enum(['true', 'false'])
      .default('false')
      .transform((v) => v === 'true'),
    PUBLIC_BASE_URL: z
      .url({ protocol: /^https?$/ })
      .transform((u) => u.replace(/\/+$/, ''))
      .optional(),
    PLATFORM_FEE_PERCENT: z.coerce.number().int().min(0).max(50).default(10),
    PAYMENT_HOLD_MINUTES: z.coerce.number().int().min(5).max(60).default(15),
    CHAPA_SECRET_KEY: z
      .string()
      .regex(/^CHAPA_(TEST|LIVE)_\S+$/, 'must be a Chapa secret key (CHAPA_TEST_… or CHAPA_LIVE_…)')
      .optional()
      .or(z.literal('').transform(() => undefined)),
    CHAPA_WEBHOOK_SECRET: z
      .string()
      .optional()
      .or(z.literal('').transform(() => undefined)),
  })
  .superRefine((env, ctx) => {
    const need = (key: keyof typeof env, why: string) => {
      if (!env[key]) ctx.addIssue({ code: 'custom', path: [key], message: `is required ${why}` });
    };
    if (env.STORE_REVIEW_PHONE && !env.STORE_REVIEW_CODE) {
      need('STORE_REVIEW_CODE', 'with STORE_REVIEW_PHONE');
    }
    if (env.STORE_REVIEW_CODE && !env.STORE_REVIEW_PHONE) {
      need('STORE_REVIEW_PHONE', 'with STORE_REVIEW_CODE');
    }
    if (env.SMS_PROVIDER === 'afromessage') {
      need('AFROMESSAGE_TOKEN', 'with SMS_PROVIDER=afromessage');
      // Testing may use AfroMessage's own sender; real customers see BOTA's verified name.
      if (env.NODE_ENV === 'production') {
        need('AFROMESSAGE_SENDER', 'in production (your verified sender name)');
      }
    }
    if (env.SMS_PROVIDER === 'geezsms') need('GEEZSMS_TOKEN', 'with SMS_PROVIDER=geezsms');
    if (env.NODE_ENV === 'production' && env.SMS_PROVIDER === 'mock') {
      ctx.addIssue({
        code: 'custom',
        path: ['SMS_PROVIDER'],
        message: 'mock SMS is not allowed in production',
      });
    }
    if (env.PAYMENTS_MOCK && env.NODE_ENV === 'production') {
      ctx.addIssue({
        code: 'custom',
        path: ['PAYMENTS_MOCK'],
        message: 'mock payments are not allowed in production',
      });
    }
    if (env.CHAPA_SECRET_KEY) {
      if (!env.CHAPA_WEBHOOK_SECRET) {
        ctx.addIssue({
          code: 'custom',
          path: ['CHAPA_WEBHOOK_SECRET'],
          message: 'is required with CHAPA_SECRET_KEY (it proves webhooks come from Chapa)',
        });
      }
      if (!env.PUBLIC_BASE_URL?.startsWith('https://')) {
        ctx.addIssue({
          code: 'custom',
          path: ['PUBLIC_BASE_URL'],
          message: 'must be an https address for Chapa (return and webhook links)',
        });
      }
      if (env.NODE_ENV === 'production' && !env.CHAPA_SECRET_KEY.startsWith('CHAPA_LIVE_')) {
        ctx.addIssue({
          code: 'custom',
          path: ['CHAPA_SECRET_KEY'],
          message: 'production needs a live key (CHAPA_LIVE_…)',
        });
      }
    }
    if (env.PAYMENTS_MOCK && !env.PUBLIC_BASE_URL) {
      ctx.addIssue({
        code: 'custom',
        path: ['PUBLIC_BASE_URL'],
        message: 'is required when payments are on (checkout pages and webhooks link back to it)',
      });
    }
    if (env.FCM_SERVICE_ACCOUNT) {
      try {
        parseServiceAccount(env.FCM_SERVICE_ACCOUNT);
      } catch {
        ctx.addIssue({
          code: 'custom',
          path: ['FCM_SERVICE_ACCOUNT'],
          message: 'must be a Firebase service-account key (JSON, or JSON in base64)',
        });
      }
    }
  });

export function loadConfig(env: Record<string, string | undefined>): Config {
  const result = envSchema.safeParse(env);
  if (!result.success) {
    throw new ConfigError(
      result.error.issues.map((issue) => `${issue.path.join('.')}: ${issue.message}`),
    );
  }
  const e = result.data;
  return {
    nodeEnv: e.NODE_ENV,
    port: e.PORT,
    host: e.HOST,
    databaseUrl: e.DATABASE_URL,
    jwtSecret: e.JWT_SECRET,
    accessTokenTtl: e.ACCESS_TOKEN_TTL,
    refreshTokenTtl: e.REFRESH_TOKEN_TTL,
    smsProvider: e.SMS_PROVIDER,
    sms:
      e.SMS_PROVIDER === 'afromessage'
        ? {
            provider: 'afromessage',
            token: e.AFROMESSAGE_TOKEN ?? '',
            sender: e.AFROMESSAGE_SENDER,
            identifierId: e.AFROMESSAGE_IDENTIFIER_ID,
          }
        : e.SMS_PROVIDER === 'geezsms'
          ? {
              provider: 'geezsms',
              token: e.GEEZSMS_TOKEN ?? '',
              shortcodeId: e.GEEZSMS_SHORTCODE_ID,
            }
          : undefined,
    storeReview:
      e.STORE_REVIEW_PHONE && e.STORE_REVIEW_CODE
        ? { phone: e.STORE_REVIEW_PHONE, code: e.STORE_REVIEW_CODE }
        : undefined,
    logLevel: e.LOG_LEVEL,
    trustProxy: e.TRUST_PROXY,
    corsOrigins: (e.CORS_ORIGINS ?? '')
      .split(',')
      .map((origin) => origin.trim())
      .filter((origin) => origin.length > 0),
    sentryDsn: e.SENTRY_DSN,
    uploadDir: e.UPLOAD_DIR,
    fcmServiceAccount: e.FCM_SERVICE_ACCOUNT
      ? parseServiceAccount(e.FCM_SERVICE_ACCOUNT)
      : undefined,
    androidApp: {
      packageName: e.ANDROID_PACKAGE_NAME,
      certFingerprints: e.ANDROID_CERT_SHA256,
    },
    payments: {
      mock: e.PAYMENTS_MOCK,
      publicBaseUrl: e.PUBLIC_BASE_URL,
      platformFeePercent: e.PLATFORM_FEE_PERCENT,
      holdMinutes: e.PAYMENT_HOLD_MINUTES,
      chapa:
        e.CHAPA_SECRET_KEY && e.CHAPA_WEBHOOK_SECRET
          ? { secretKey: e.CHAPA_SECRET_KEY, webhookSecret: e.CHAPA_WEBHOOK_SECRET }
          : undefined,
    },
  };
}
