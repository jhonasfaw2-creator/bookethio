import { z } from 'zod';

export const REVIEW_WINDOW_DAYS = 30;
const MAX_TEXT = 1000;

const optionalText = z
  .string()
  .trim()
  .max(MAX_TEXT)
  .optional()
  .transform((v) => (v === undefined || v === '' ? null : v));

export const createReviewBody = z.object({
  rating: z.number().int().min(1).max(5),
  comment: optionalText,
});
export type CreateReviewBody = z.infer<typeof createReviewBody>;

export const replyBody = z.object({ reply: z.string().trim().min(1).max(MAX_TEXT) });

export const reviewResponse = z.object({
  id: z.string(),
  authorName: z.string(),
  rating: z.number(),
  comment: z.string().nullable(),
  reply: z.string().nullable(),
  createdAt: z.string(),
});
export type ReviewResponse = z.infer<typeof reviewResponse>;

export const reviewListQuery = z.object({
  limit: z.coerce.number().int().min(1).max(50).default(20),
  offset: z.coerce.number().int().min(0).default(0),
});

export const reviewListResponse = z.object({
  reviews: z.array(reviewResponse),
  total: z.number().int(),
});

export const reviewIdParams = z.object({ id: z.string() });

/** Why someone reports a review (App Store Guideline 1.2). */
export const REPORT_REASONS = [
  'Rude or offensive',
  'Spam or fake',
  'Shares personal details',
  'Something else',
] as const;
export const reportBody = z.object({ reason: z.enum(REPORT_REASONS) });

/** A review hides itself once this many different people report it. */
export const HIDE_AFTER_REPORTS = 3;

export const reportedReview = z.object({
  id: z.string(),
  businessId: z.string(),
  businessName: z.string(),
  authorName: z.string(),
  rating: z.number(),
  comment: z.string().nullable(),
  hidden: z.boolean(),
  reports: z.number().int(),
  reasons: z.array(z.string()),
  lastReportedAt: z.string(),
});
export type ReportedReview = z.infer<typeof reportedReview>;
export const reportedReviewsResponse = z.object({ reviews: z.array(reportedReview) });
export const moderateBody = z.object({ hidden: z.boolean() });
