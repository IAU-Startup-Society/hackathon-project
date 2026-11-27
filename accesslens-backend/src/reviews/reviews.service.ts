import { Inject, Injectable } from '@nestjs/common';
import type { ListReviewsQuery, PutMyReviewRequest, Review, ReviewList } from '@accesslens/contracts';
import { ReviewAnswers } from '@accesslens/contracts';
import pg from 'pg';
import type { AuthUser } from '../auth/auth-user.js';
import { uuidv7 } from '../common/ids.js';
import { ProblemException, ValidationProblemException } from '../common/problem/problem.js';
import { PG_POOL } from '../db/database.js';
import { PlacesRepository } from '../places/places.repository.js';
import { PlacesService } from '../places/places.service.js';

interface ReviewRow {
  id: string;
  place_id: string;
  author_id: string;
  display_handle: string | null;
  visit_date: string | null;
  answers: Record<string, unknown>;
  body: string | null;
  language: string | null;
  updated_at: Date;
}

const DEFAULT_LIMIT = 20;

/** Reviews are visitor experience, kept apart from facts; they never reach the engine (06 §4.7). */
@Injectable()
export class ReviewsService {
  constructor(
    @Inject(PG_POOL) private readonly pool: pg.Pool,
    private readonly places: PlacesRepository,
    private readonly placesService: PlacesService,
  ) {}

  private async requirePlace(placeId: string): Promise<void> {
    const place = await this.places.findById(placeId, this.placesService.includeFixtures);
    if (!place) throw new ProblemException('not_found', 'No such place.');
  }

  async putMine(user: AuthUser, placeId: string, body: PutMyReviewRequest): Promise<Review> {
    await this.requirePlace(placeId);
    const answers = ReviewAnswers.parse(body.answers);
    const text = body.body && body.body.length > 0 ? body.body : null;
    const { rows } = await this.pool.query<ReviewRow>(
      `WITH up AS (
         INSERT INTO reviews (id, place_id, author_id, visit_date, answers, body, language)
         VALUES ($1, $2, $3, $4::date, $5::jsonb, $6, $7)
         ON CONFLICT (place_id, author_id) DO UPDATE
           SET visit_date = EXCLUDED.visit_date, answers = EXCLUDED.answers, body = EXCLUDED.body,
               language = EXCLUDED.language, updated_at = now()
         RETURNING *)
       SELECT up.id, up.place_id, up.author_id, u.display_handle, up.visit_date::text AS visit_date, up.answers, up.body, up.language, up.updated_at
       FROM up JOIN users u ON u.id = up.author_id`,
      [uuidv7(), placeId, user.id, body.visitDate ?? null, JSON.stringify(answers), text, body.language ?? null],
    );
    return toReview(rows[0]!, user.id);
  }

  async list(user: AuthUser, placeId: string, query: ListReviewsQuery): Promise<ReviewList> {
    await this.requirePlace(placeId);
    const limit = query.limit ?? DEFAULT_LIMIT;
    const cursor = query.cursor ? decodeCursor(query.cursor) : null;
    const [page, summary] = await Promise.all([
      this.pool.query<ReviewRow>(
        `SELECT r.id, r.place_id, r.author_id, u.display_handle, r.visit_date::text AS visit_date, r.answers, r.body, r.language, r.updated_at
         FROM reviews r JOIN users u ON u.id = r.author_id
         WHERE r.place_id = $1 AND r.moderation_state = 'visible'
           AND ($2::timestamptz IS NULL OR (r.updated_at, r.id) < ($2::timestamptz, $3::uuid))
         ORDER BY r.updated_at DESC, r.id DESC
         LIMIT $4`,
        [placeId, cursor?.at ?? null, cursor?.id ?? null, limit + 1],
      ),
      this.pool.query<Record<string, string>>(
        `SELECT count(*) AS count,
                count(*) FILTER (WHERE answers->>'stepFreeEntry' = 'yes') AS sfe_yes,
                count(*) FILTER (WHERE answers->>'stepFreeEntry' = 'no') AS sfe_no,
                count(*) FILTER (WHERE answers->>'stepFreeEntry' = 'partly') AS sfe_partly,
                count(*) FILTER (WHERE answers->>'restroomUsable' = 'yes') AS rr_yes,
                count(*) FILTER (WHERE answers->>'restroomUsable' = 'no') AS rr_no,
                count(*) FILTER (WHERE answers->>'restroomUsable' = 'not_applicable') AS rr_na,
                count(*) FILTER (WHERE answers->>'restSpots' = 'yes') AS rs_yes,
                count(*) FILTER (WHERE answers->>'restSpots' = 'no') AS rs_no
         FROM reviews WHERE place_id = $1 AND moderation_state = 'visible'`,
        [placeId],
      ),
    ]);
    const rows = page.rows.slice(0, limit);
    const last = rows[rows.length - 1];
    const s = summary.rows[0]!;
    const n = (k: string) => Number(s[k] ?? 0);
    return {
      items: rows.map((r) => toReview(r, user.id)),
      nextCursor: page.rows.length > limit && last ? encodeCursor(last.updated_at, last.id) : null,
      summary: {
        count: n('count'),
        stepFreeEntry: { yes: n('sfe_yes'), no: n('sfe_no'), partly: n('sfe_partly') },
        restroomUsable: { yes: n('rr_yes'), no: n('rr_no'), not_applicable: n('rr_na') },
        restSpots: { yes: n('rs_yes'), no: n('rs_no') },
      },
    };
  }
}

function toReview(r: ReviewRow, me: string): Review {
  const a = ReviewAnswers.parse(r.answers);
  return {
    id: r.id,
    placeId: r.place_id,
    authorHandle: r.display_handle,
    isMine: r.author_id === me,
    visitDate: r.visit_date,
    answers: a,
    body: r.body,
    language: r.language === 'en' || r.language === 'tr' ? r.language : null,
    updatedAt: r.updated_at.toISOString(),
  };
}

function encodeCursor(at: Date, id: string): string {
  return Buffer.from(`${at.toISOString()}|${id}`).toString('base64url');
}

function decodeCursor(raw: string): { at: string; id: string } {
  const [at, id] = Buffer.from(raw, 'base64url').toString('utf8').split('|');
  if (!at || !id || Number.isNaN(Date.parse(at)) || !/^[0-9a-f-]{36}$/i.test(id)) {
    throw new ValidationProblemException([{ pointer: '/query/cursor', message: 'Invalid cursor' }]);
  }
  return { at, id };
}
