import { Controller, Get, Param } from '@nestjs/common';
import { type CheckpointChain, PlaceIdParams } from '@accesslens/contracts';
import { ChainService } from './chain.service.js';

/** P05-T06 — linear chain view of a place. */
@Controller('places/:placeId')
export class ChainController {
  constructor(private readonly chain: ChainService) {}

  /** getPlaceChain */
  @Get('chain')
  get(@Param({ schema: PlaceIdParams }) params: PlaceIdParams): Promise<CheckpointChain> {
    return this.chain.chain(params.placeId);
  }
}
