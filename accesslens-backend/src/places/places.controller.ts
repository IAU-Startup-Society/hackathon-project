import { Controller, Get, Param, Query } from '@nestjs/common';
import { ListPlacesQuery, PlaceIdParams, type PlaceDetail, type PlaceList } from '@accesslens/contracts';
import { PlacesService } from './places.service.js';

@Controller('places')
export class PlacesController {
  constructor(private readonly places: PlacesService) {}

  /** listPlaces — `?bbox=minLon,minLat,maxLon,maxLat` (longitude first), `category?`, `limit?` */
  @Get()
  list(@Query({ schema: ListPlacesQuery }) query: ListPlacesQuery): Promise<PlaceList> {
    return this.places.list(query);
  }

  /** getPlace — 404 not_found when missing, hidden, or a fixture in production */
  @Get(':placeId')
  detail(@Param({ schema: PlaceIdParams }) params: PlaceIdParams): Promise<PlaceDetail> {
    return this.places.detail(params.placeId);
  }
}
