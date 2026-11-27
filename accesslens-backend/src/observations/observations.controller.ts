import { Body, Controller, HttpCode, Param, Patch, Post } from '@nestjs/common';
import {
  type AnchorRecorded,
  type Observation,
  ObservationIdParams,
  RecordAnchorRequest,
  ReviewObservationRequest,
} from '@accesslens/contracts';
import { type AuthUser, CurrentUser } from '../auth/auth-user.js';
import { ObservationsService } from './observations.service.js';

@Controller('observations')
export class ObservationsController {
  constructor(private readonly observations: ObservationsService) {}

  /** reviewObservation — confirm / correct / reject an unpublished observation (owner only). */
  @Patch(':observationId')
  @HttpCode(200)
  review(
    @CurrentUser() user: AuthUser,
    @Param({ schema: ObservationIdParams }) params: ObservationIdParams,
    @Body({ schema: ReviewObservationRequest }) body: ReviewObservationRequest,
  ): Promise<Observation> {
    return this.observations.review(user, params.observationId, body);
  }

  /** recordObservationAnchor — diagnostic AR placement record (06 §4.5). */
  @Post(':observationId/anchors')
  @HttpCode(201)
  anchor(
    @CurrentUser() user: AuthUser,
    @Param({ schema: ObservationIdParams }) params: ObservationIdParams,
    @Body({ schema: RecordAnchorRequest }) body: RecordAnchorRequest,
  ): Promise<AnchorRecorded> {
    return this.observations.recordAnchor(user, params.observationId, body);
  }
}
