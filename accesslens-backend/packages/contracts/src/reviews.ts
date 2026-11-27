/**
 * Structured reviews (06 §4.7, 07 §4.9). Phase 03, P1. Reviews are subjective visitor experience:
 * shown apart from facts and never fed to the engine.
 */
import { z } from 'zod';
import { Timestamp, Uuid } from './common.js';

export const REVIEW_YES_NO_PARTLY = ['yes', 'no', 'partly', 'not_checked'] as const;
export const REVIEW_RESTROOM = ['yes', 'no', 'not_applicable', 'not_checked'] as const;
export const REVIEW_YES_NO = ['yes', 'no', 'not_checked'] as const;

export const ReviewAnswers = z
  .object({
    stepFreeEntry: z.enum(REVIEW_YES_NO_PARTLY).default('not_checked'),
    passageQuality: z.number().int().min(1).max(5).nullable().default(null),
    restroomUsable: z.enum(REVIEW_RESTROOM).default('not_checked'),
    restSpots: z.enum(REVIEW_YES_NO).default('not_checked'),
    overall: z.number().int().min(1).max(5).nullable().default(null),
  })
  .strict()
  .meta({ id: 'ReviewAnswers' });
export type ReviewAnswers = z.infer<typeof ReviewAnswers>;

export const PutMyReviewRequest = z
  .object({
    visitDate: z.iso.date().nullable().optional(),
    answers: ReviewAnswers,
    body: z.string().trim().max(2000).nullable().optional(),
    language: z.enum(['en', 'tr']).nullable().optional(),
  })
  .strict()
  .meta({ id: 'PutMyReviewRequest' });
export type PutMyReviewRequest = z.infer<typeof PutMyReviewRequest>;

export const Review = z.object({
  id: Uuid,
  placeId: Uuid,
  /** Pseudonymous handle; `null` for guests ("Visitor"). */
  authorHandle: z.string().nullable(),
  isMine: z.boolean(),
  visitDate: z.iso.date().nullable(),
  answers: z.object({
    stepFreeEntry: z.enum(REVIEW_YES_NO_PARTLY),
    passageQuality: z.number().int().min(1).max(5).nullable(),
    restroomUsable: z.enum(REVIEW_RESTROOM),
    restSpots: z.enum(REVIEW_YES_NO),
    overall: z.number().int().min(1).max(5).nullable(),
  }),
  body: z.string().nullable(),
  language: z.enum(['en', 'tr']).nullable(),
  updatedAt: Timestamp,
}).meta({ id: 'Review' });
export type Review = z.infer<typeof Review>;

const counts = <T extends readonly string[]>(values: T) =>
  z.object(Object.fromEntries(values.filter((v) => v !== 'not_checked').map((v) => [v, z.number().int().min(0)])) as Record<Exclude<T[number], 'not_checked'>, z.ZodNumber>);

/** "Step-free entry: 3 yes · 1 partly" (04 §5.4 item 6) over all visible reviews. */
export const ReviewSummary = z.object({
  count: z.number().int().min(0),
  stepFreeEntry: counts(REVIEW_YES_NO_PARTLY),
  restroomUsable: counts(REVIEW_RESTROOM),
  restSpots: counts(REVIEW_YES_NO),
}).meta({ id: 'ReviewSummary' });

export const ReviewList = z.object({
  items: z.array(Review),
  nextCursor: z.string().nullable(),
  summary: ReviewSummary,
}).meta({ id: 'ReviewList' });
export type ReviewList = z.infer<typeof ReviewList>;

export const ListReviewsQuery = z.object({
  cursor: z.string().max(200).optional(),
  limit: z.coerce.number().int().min(1).max(50).optional(),
});
export type ListReviewsQuery = z.infer<typeof ListReviewsQuery>;
