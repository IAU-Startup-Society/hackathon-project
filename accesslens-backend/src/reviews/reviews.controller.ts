import { Body, Controller, Get, Param, Put, Query } from '@nestjs/common';
import { ListReviewsQuery, PlaceIdParams, PutMyReviewRequest, type Review, type ReviewList } from '@accesslens/contracts';
import { type AuthUser, CurrentUser } from '../auth/auth-user.js';
import { ReviewsService } from './reviews.service.js';

@Controller('places/:placeId/reviews')
export class ReviewsController {
  constructor(private readonly reviews: ReviewsService) {}

  /** listPlaceReviews — newest first, visible reviews only. */
  @Get()
  list(
    @CurrentUser() user: AuthUser,
    @Param({ schema: PlaceIdParams }) params: PlaceIdParams,
    @Query({ schema: ListReviewsQuery }) query: ListReviewsQuery,
  ): Promise<ReviewList> {
    return this.reviews.list(user, params.placeId, query);
  }

  /** putMyReview — create or replace my review of this place (one per user and place). */
  @Put('me')
  putMine(
    @CurrentUser() user: AuthUser,
    @Param({ schema: PlaceIdParams }) params: PlaceIdParams,
    @Body({ schema: PutMyReviewRequest }) body: PutMyReviewRequest,
  ): Promise<Review> {
    return this.reviews.putMine(user, params.placeId, body);
  }
}
