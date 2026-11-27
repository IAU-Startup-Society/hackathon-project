import { Body, Controller, Get, HttpCode, Param, Post } from '@nestjs/common';
import {
  CreateHotspotRequest,
  CreateTourLinkRequest,
  CreateTourNodeRequest,
  CreateTourRequest,
  PlaceIdParams,
  PublishTourRequest,
  type TourDetail,
  TourIdParams,
  type TourItemCreated,
  type TourList,
} from '@accesslens/contracts';
import { type AuthUser, CurrentUser } from '../auth/auth-user.js';
import { ToursService } from './tours.service.js';

/** 07 §4.9 — AccessView tours. Reads: any signed-in user (drafts: author only). Authoring: contributor. */
@Controller()
export class ToursController {
  constructor(private readonly tours: ToursService) {}

  /** listPlaceTours */
  @Get('places/:placeId/tours')
  listForPlace(@Param({ schema: PlaceIdParams }) params: PlaceIdParams): Promise<TourList> {
    return this.tours.listForPlace(params.placeId);
  }

  /** getTour */
  @Get('tours/:tourId')
  get(@CurrentUser() user: AuthUser, @Param({ schema: TourIdParams }) params: TourIdParams): Promise<TourDetail> {
    return this.tours.get(user, params.tourId);
  }

  /** createTour — 201 draft */
  @Post('tours')
  @HttpCode(201)
  create(@CurrentUser() user: AuthUser, @Body({ schema: CreateTourRequest }) body: CreateTourRequest): Promise<TourDetail> {
    return this.tours.create(user, body);
  }

  /** createTourNode */
  @Post('tours/:tourId/nodes')
  @HttpCode(201)
  addNode(
    @CurrentUser() user: AuthUser,
    @Param({ schema: TourIdParams }) params: TourIdParams,
    @Body({ schema: CreateTourNodeRequest }) body: CreateTourNodeRequest,
  ): Promise<TourItemCreated> {
    return this.tours.addNode(user, params.tourId, body);
  }

  /** createTourLink */
  @Post('tours/:tourId/links')
  @HttpCode(201)
  addLink(
    @CurrentUser() user: AuthUser,
    @Param({ schema: TourIdParams }) params: TourIdParams,
    @Body({ schema: CreateTourLinkRequest }) body: CreateTourLinkRequest,
  ): Promise<TourItemCreated> {
    return this.tours.addLink(user, params.tourId, body);
  }

  /** createTourHotspot */
  @Post('tours/:tourId/hotspots')
  @HttpCode(201)
  addHotspot(
    @CurrentUser() user: AuthUser,
    @Param({ schema: TourIdParams }) params: TourIdParams,
    @Body({ schema: CreateHotspotRequest }) body: CreateHotspotRequest,
  ): Promise<TourItemCreated> {
    return this.tours.addHotspot(user, params.tourId, body);
  }

  /** publishTour — 200 published detail, 409 conflict with errors[] */
  @Post('tours/:tourId/publish')
  @HttpCode(200)
  publish(
    @CurrentUser() user: AuthUser,
    @Param({ schema: TourIdParams }) params: TourIdParams,
    @Body({ schema: PublishTourRequest }) body: PublishTourRequest,
  ): Promise<TourDetail> {
    return this.tours.publish(user, params.tourId, body);
  }
}
