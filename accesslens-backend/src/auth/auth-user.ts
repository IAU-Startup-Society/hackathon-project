import { createParamDecorator, type ExecutionContext, SetMetadata } from '@nestjs/common';
import type { User, UserKind, UserRole } from '@accesslens/contracts';
import type { FastifyRequest } from 'fastify';

/** The authenticated caller, loaded from the database on every request (roles take effect immediately). */
export interface AuthUser {
  id: string;
  kind: UserKind;
  role: UserRole;
  displayHandle: string | null;
  sessionId: string;
}

export type AuthenticatedRequest = FastifyRequest & { user?: AuthUser };

export function toContractUser(user: Omit<AuthUser, 'sessionId'>): User {
  return { id: user.id, kind: user.kind, role: user.role, displayHandle: user.displayHandle };
}

export const IS_PUBLIC = 'accesslens:isPublic';
/** Route needs no bearer token (contract `auth: 'none'`). Everything else is bearer by default. */
export const Public = () => SetMetadata(IS_PUBLIC, true);

export const CurrentUser = createParamDecorator((_data: unknown, ctx: ExecutionContext): AuthUser => {
  const user = ctx.switchToHttp().getRequest<AuthenticatedRequest>().user;
  if (!user) throw new Error('CurrentUser used on a public route');
  return user;
});
