import { Controller, Get, Param, Query } from '@nestjs/common';
import { ListPlacesQuery, PlaceIdParams, SearchPlacesQuery, type PlaceDetail, type PlaceList } from '@accesslens/contracts';
import { PlacesService } from './places.service.js';

@Controller('places')
export class PlacesController {
  constructor(private readonly places: PlacesService) {}

  /** listPlaces — `?bbox=minLon,minLat,maxLon,maxLat` (longitude first), `category?`, `limit?` */
  @Get()
  list(@Query({ schema: ListPlacesQuery }) query: ListPlacesQuery): Promise<PlaceList> {
    return this.places.list(query);
  }

  /** searchPlaces — `?q=&near=lat,lon&limit=` (static route; Fastify matches it before `:placeId`). */
  @Get('search')
  search(@Query({ schema: SearchPlacesQuery }) query: SearchPlacesQuery): Promise<PlaceList> {
    return this.places.search(query);
  }

  /** getPlace — 404 not_found when missing, hidden, or a fixture in production */
  @Get(':placeId')
  detail(@Param({ schema: PlaceIdParams }) params: PlaceIdParams): Promise<PlaceDetail> {
    return this.places.detail(params.placeId);
  }
}
