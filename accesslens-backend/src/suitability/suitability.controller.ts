import { Body, Controller, HttpCode, Post } from '@nestjs/common';
import {
  EvaluateSuitabilityRequest,
  QueryPlacesRequest,
  type EvaluateSuitabilityResponse,
  type QueryPlacesResponse,
} from '@accesslens/contracts';
import { SuitabilityService } from './suitability.service.js';

/** Profiles arrive in request bodies only (never in URLs) and are never logged (07 §1.6, ADR-014). */
@Controller()
export class SuitabilityController {
  constructor(private readonly suitability: SuitabilityService) {}

  /** evaluateSuitability — results for up to 50 places. */
  @Post('suitability/evaluate')
  @HttpCode(200)
  evaluate(@Body({ schema: EvaluateSuitabilityRequest }) body: EvaluateSuitabilityRequest): Promise<EvaluateSuitabilityResponse> {
    return this.suitability.evaluate(body);
  }

  /** queryPlaces — viewport with personal status per place. */
  @Post('places/query')
  @HttpCode(200)
  query(@Body({ schema: QueryPlacesRequest }) body: QueryPlacesRequest): Promise<QueryPlacesResponse> {
    return this.suitability.query(body);
  }
}
