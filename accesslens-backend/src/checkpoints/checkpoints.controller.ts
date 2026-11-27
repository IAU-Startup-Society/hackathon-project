import { Body, Controller, Get, HttpCode, Param, Post } from '@nestjs/common';
import {
  type Checkpoint,
  type CheckpointConnection,
  type CheckpointConnectionList,
  type CheckpointList,
  CreateCheckpointRequest,
  CreateConnectionRequest,
  PlaceIdParams,
} from '@accesslens/contracts';
import { type AuthUser, CurrentUser } from '../auth/auth-user.js';
import { CheckpointsService } from './checkpoints.service.js';

/** 07 §4.5 — checkpoints and connections of a place. Writes need the contributor role. */
@Controller('places/:placeId')
export class CheckpointsController {
  constructor(private readonly checkpoints: CheckpointsService) {}

  /** listCheckpoints */
  @Get('checkpoints')
  list(@Param({ schema: PlaceIdParams }) params: PlaceIdParams): Promise<CheckpointList> {
    return this.checkpoints.list(params.placeId);
  }

  /** createCheckpoint — 201 Checkpoint */
  @Post('checkpoints')
  @HttpCode(201)
  create(
    @CurrentUser() user: AuthUser,
    @Param({ schema: PlaceIdParams }) params: PlaceIdParams,
    @Body({ schema: CreateCheckpointRequest }) body: CreateCheckpointRequest,
  ): Promise<Checkpoint> {
    return this.checkpoints.create(user, params.placeId, body);
  }

  /** listConnections */
  @Get('connections')
  listConnections(@Param({ schema: PlaceIdParams }) params: PlaceIdParams): Promise<CheckpointConnectionList> {
    return this.checkpoints.listConnections(params.placeId);
  }

  /** createConnection — 201 CheckpointConnection */
  @Post('connections')
  @HttpCode(201)
  createConnection(
    @CurrentUser() user: AuthUser,
    @Param({ schema: PlaceIdParams }) params: PlaceIdParams,
    @Body({ schema: CreateConnectionRequest }) body: CreateConnectionRequest,
  ): Promise<CheckpointConnection> {
    return this.checkpoints.createConnection(user, params.placeId, body);
  }
}
