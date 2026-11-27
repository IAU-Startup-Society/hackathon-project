import { type CanActivate, type ExecutionContext, Injectable } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { ThrottlerGuard } from '@nestjs/throttler';
import { ProblemException } from '../common/problem/problem.js';
import { AuthService } from './auth.service.js';
import { type AuthenticatedRequest, IS_PUBLIC } from './auth-user.js';
import { TokenService } from './tokens.js';

/** Bearer authentication for every route except those marked @Public() (contract `auth: 'bearer'`). */
@Injectable()
export class BearerAuthGuard implements CanActivate {
  constructor(
    private readonly reflector: Reflector,
    private readonly tokens: TokenService,
    private readonly auth: AuthService,
  ) {}

  async canActivate(ctx: ExecutionContext): Promise<boolean> {
    if (ctx.getType() !== 'http') return true;
    const isPublic = this.reflector.getAllAndOverride<boolean>(IS_PUBLIC, [ctx.getHandler(), ctx.getClass()]);
    if (isPublic) return true;

    const req = ctx.switchToHttp().getRequest<AuthenticatedRequest>();
    const header = req.headers.authorization;
    const match = typeof header === 'string' ? /^Bearer ([A-Za-z0-9._~+/=-]+)$/.exec(header) : null;
    if (!match) throw new ProblemException('unauthorized', 'A bearer token is required.');

    const claims = await this.tokens.verifyAccessToken(match[1]!);
    const user = claims ? await this.auth.resolveSession(claims.userId, claims.sessionId) : null;
    if (!user) throw new ProblemException('unauthorized', 'The access token is invalid or has expired.');
    req.user = user;
    return true;
  }
}

/**
 * 07 §3.3 "other endpoints 120 requests/minute per user": authenticated callers are keyed by
 * user id, anonymous ones by client IP. Runs after BearerAuthGuard (registration order).
 */
@Injectable()
export class UserThrottlerGuard extends ThrottlerGuard {
  protected override async getTracker(req: Record<string, unknown>): Promise<string> {
    const { user, ip } = req as unknown as AuthenticatedRequest;
    return user ? `user:${user.id}` : `ip:${String(ip)}`;
  }
}
