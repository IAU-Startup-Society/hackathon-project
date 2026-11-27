import { Body, Controller, Get, HttpCode, Post } from '@nestjs/common';
import {
  CreateGuestSessionRequest,
  type GuestSession,
  RedeemInviteRequest,
  type RedeemInviteResponse,
  RefreshSessionRequest,
  type TokenPair,
  type User,
} from '@accesslens/contracts';
import { AuthService } from './auth.service.js';
import { type AuthUser, CurrentUser, Public, toContractUser } from './auth-user.js';

// The body is optional for createGuestSession: an absent body arrives as undefined.
const OptionalGuestBody = CreateGuestSessionRequest.optional();

@Controller()
export class AuthController {
  constructor(private readonly auth: AuthService) {}

  /** createGuestSession — 201 GuestSession */
  @Public()
  @Post('auth/guest')
  @HttpCode(201)
  createGuest(@Body({ schema: OptionalGuestBody }) body: CreateGuestSessionRequest | undefined): Promise<GuestSession> {
    return this.auth.createGuest(body?.clientLabel);
  }

  /** refreshSession — 200 TokenPair; reuse of a rotated token revokes the family → 401 */
  @Public()
  @Post('auth/refresh')
  @HttpCode(200)
  refresh(@Body({ schema: RefreshSessionRequest }) body: RefreshSessionRequest): Promise<TokenPair> {
    return this.auth.refresh(body.refreshToken);
  }

  /** redeemInvite — 200 RedeemInviteResponse; unknown/expired/used code → 404, handle taken → 409 */
  @Post('auth/invite/redeem')
  @HttpCode(200)
  async redeem(
    @CurrentUser() user: AuthUser,
    @Body({ schema: RedeemInviteRequest }) body: RedeemInviteRequest,
  ): Promise<RedeemInviteResponse> {
    return { user: await this.auth.redeemInvite(user, body.code, body.displayHandle) };
  }

  /** getMe — 200 User */
  @Get('me')
  me(@CurrentUser() user: AuthUser): User {
    return toContractUser(user);
  }
}
