import { z } from 'zod';

export const MAX_DAYS_AHEAD = 60;

export const slotsQuery = z.object({
  serviceId: z.string(),
  days: z.coerce.number().int().min(1).max(MAX_DAYS_AHEAD).default(14),
});

export const slotsResponse = z.object({
  days: z.array(
    z.object({
      date: z.string(),
      isOpen: z.boolean(),
      slots: z.array(z.object({ id: z.string(), start: z.string(), available: z.boolean() })),
    }),
  ),
});
export type SlotsResponse = z.infer<typeof slotsResponse>;
