import { Body, Controller, HttpCode, Post } from '@nestjs/common';
import { CreatePlaceRequest, type PlaceDetail } from '@accesslens/contracts';
import { type AuthUser, CurrentUser } from '../auth/auth-user.js';
import { PlacesWriteService } from './places-write.service.js';

@Controller('places')
export class PlacesWriteController {
  constructor(private readonly service: PlacesWriteService) {}

  /** createPlace — 201 PlaceDetail; 409 possible_duplicate with `candidates[]` (07 §4.3, ADR-021). */
  @Post()
  @HttpCode(201)
  create(@CurrentUser() user: AuthUser, @Body({ schema: CreatePlaceRequest }) body: CreatePlaceRequest): Promise<PlaceDetail> {
    return this.service.create(user, body);
  }
}
