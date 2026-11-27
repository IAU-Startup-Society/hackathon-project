import { Body, Controller, HttpCode, Param, Patch, Post } from '@nestjs/common';
import {
  type AnchorRecorded,
  CreateMeasurementRequest,
  CreateVerificationRequest,
  type Measurement,
  type VerificationRecorded,
  type Observation,
  ObservationIdParams,
  RecordAnchorRequest,
  ReviewObservationRequest,
} from '@accesslens/contracts';
import { type AuthUser, CurrentUser } from '../auth/auth-user.js';
import { ObservationFactsService } from './observation-facts.service.js';
import { ObservationsService } from './observations.service.js';

@Controller('observations')
export class ObservationsController {
  constructor(
    private readonly observations: ObservationsService,
    private readonly facts: ObservationFactsService,
  ) {}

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

  /** createMeasurement — owner of a draft, or a contributor for a published observation (P04-T10). */
  @Post(':observationId/measurements')
  @HttpCode(201)
  measurement(
    @CurrentUser() user: AuthUser,
    @Param({ schema: ObservationIdParams }) params: ObservationIdParams,
    @Body({ schema: CreateMeasurementRequest }) body: CreateMeasurementRequest,
  ): Promise<Measurement> {
    return this.facts.addMeasurement(user, params.observationId, body);
  }

  /** createVerification — confirm / dispute / outdated / resolved by another contributor (P03-T11). */
  @Post(':observationId/verifications')
  @HttpCode(201)
  verification(
    @CurrentUser() user: AuthUser,
    @Param({ schema: ObservationIdParams }) params: ObservationIdParams,
    @Body({ schema: CreateVerificationRequest }) body: CreateVerificationRequest,
  ): Promise<VerificationRecorded> {
    return this.facts.verify(user, params.observationId, body);
  }
}
