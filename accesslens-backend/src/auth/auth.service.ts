import { Inject, Injectable } from '@nestjs/common';
import type { GuestSession, TokenPair, User, UserRole } from '@accesslens/contracts';
import { USER_ROLES } from '@accesslens/contracts';
import { and, eq, gt, isNull, sql } from 'drizzle-orm';
import { uuidv7 } from '../common/ids.js';
import { ProblemException } from '../common/problem/problem.js';
import { DRIZZLE, type Database } from '../db/database.js';
import { authSessions, inviteCodes, users } from '../db/schema.js';
import { type AuthUser, toContractUser } from './auth-user.js';
import { hashInviteCode } from './invite-code.js';
import { hashRefreshToken, TokenService } from './tokens.js';

type Tx = Parameters<Parameters<Database['transaction']>[0]>[0];

const unauthorized = () => new ProblemException('unauthorized', 'The session is invalid or has expired.');

/**
 * Guest sessions, refresh rotation with reuse detection, invite redemption (07 §3.1, ADR-013).
 *
 * Rotation model: refreshing creates a child session (`rotated_from_id` = parent) and leaves
 * the parent's `revoked_at` NULL, so access tokens already issued for it stay valid until they
 * expire. A parent that already has a child is "rotated"; presenting its refresh token again is
 * reuse and revokes the whole family (every session reachable through `rotated_from_id`).
 */
@Injectable()
export class AuthService {
  constructor(
    @Inject(DRIZZLE) private readonly db: Database,
    private readonly tokens: TokenService,
  ) {}

  async createGuest(clientLabel?: string): Promise<GuestSession> {
    const now = new Date();
    const userId = uuidv7();
    return this.db.transaction(async (tx) => {
      await tx.insert(users).values({
        id: userId,
        kind: 'guest',
        role: 'viewer',
        authProvider: 'guest',
        lastSeenAt: now,
      });
      const pair = await this.openSession(tx, userId, clientLabel ?? null, null, now);
      return { ...pair, user: { id: userId, kind: 'guest', role: 'viewer', displayHandle: null } };
    });
  }

  async refresh(refreshToken: string): Promise<TokenPair> {
    const now = new Date();
    const outcome = await this.db.transaction(async (tx) => {
      const [session] = await tx
        .select()
        .from(authSessions)
        .where(eq(authSessions.refreshTokenHash, hashRefreshToken(refreshToken)))
        .for('update');
      if (!session) return { kind: 'invalid' as const };
      if (session.revokedAt || session.expiresAt <= now) return { kind: 'invalid' as const };

      const [child] = await tx
        .select({ id: authSessions.id })
        .from(authSessions)
        .where(eq(authSessions.rotatedFromId, session.id))
        .limit(1);
      if (child) {
        await this.revokeFamily(tx, session.id, now);
        return { kind: 'reuse' as const };
      }

      const [user] = await tx
        .select({ id: users.id })
        .from(users)
        .where(and(eq(users.id, session.userId), isNull(users.deletedAt)));
      if (!user) return { kind: 'invalid' as const };

      await tx.update(users).set({ lastSeenAt: now }).where(eq(users.id, user.id));
      const pair = await this.openSession(tx, session.userId, session.clientLabel, session.id, now);
      return { kind: 'ok' as const, pair };
    });
    // Reuse revocation is committed before answering 401.
    if (outcome.kind !== 'ok') throw unauthorized();
    return outcome.pair;
  }

  async redeemInvite(caller: AuthUser, code: string, displayHandle: string): Promise<User> {
    const now = new Date();
    return this.db.transaction(async (tx) => {
      const [invite] = await tx
        .select()
        .from(inviteCodes)
        .where(eq(inviteCodes.codeHash, hashInviteCode(code)))
        .for('update');
      // Unknown, expired and used-up codes look the same to the caller (no existence leak).
      if (!invite || invite.expiresAt <= now || invite.uses >= invite.maxUses) {
        throw new ProblemException('not_found', 'This invite code is not valid.');
      }

      const [taken] = await tx
        .select({ id: users.id })
        .from(users)
        .where(and(eq(users.displayHandle, displayHandle), sql`${users.id} <> ${caller.id}`))
        .limit(1);
      if (taken) throw new ProblemException('conflict', 'This handle is already taken.');

      const [current] = await tx.select().from(users).where(eq(users.id, caller.id)).for('update');
      if (!current) throw unauthorized();
      const role = higherRole(current.role as UserRole, invite.roleGranted as UserRole);

      try {
        await tx
          .update(users)
          .set({ role, displayHandle, authProvider: 'invite', lastSeenAt: now })
          .where(eq(users.id, caller.id));
      } catch (e) {
        if (isUniqueViolation(e, 'users_display_handle_unique')) {
          throw new ProblemException('conflict', 'This handle is already taken.');
        }
        throw e;
      }
      await tx
        .update(inviteCodes)
        .set({ uses: sql`${inviteCodes.uses} + 1` })
        .where(eq(inviteCodes.id, invite.id));

      return toContractUser({ id: current.id, kind: current.kind as AuthUser['kind'], role, displayHandle });
    });
  }

  /** Resolves an access token's session to the current user, or null (→ 401). */
  async resolveSession(userId: string, sessionId: string): Promise<AuthUser | null> {
    const [row] = await this.db
      .select({
        id: users.id,
        kind: users.kind,
        role: users.role,
        displayHandle: users.displayHandle,
      })
      .from(authSessions)
      .innerJoin(users, eq(users.id, authSessions.userId))
      .where(
        and(
          eq(authSessions.id, sessionId),
          eq(authSessions.userId, userId),
          isNull(authSessions.revokedAt),
          gt(authSessions.expiresAt, new Date()),
          isNull(users.deletedAt),
        ),
      );
    if (!row) return null;
    return {
      id: row.id,
      kind: row.kind as AuthUser['kind'],
      role: row.role as AuthUser['role'],
      displayHandle: row.displayHandle,
      sessionId,
    };
  }

  private async openSession(
    tx: Tx,
    userId: string,
    clientLabel: string | null,
    rotatedFromId: string | null,
    now: Date,
  ): Promise<TokenPair> {
    const sessionId = uuidv7();
    const refreshToken = this.tokens.newRefreshToken();
    const refreshExpiresAt = this.tokens.refreshExpiry(now);
    try {
      await tx.insert(authSessions).values({
        id: sessionId,
        userId,
        refreshTokenHash: hashRefreshToken(refreshToken),
        expiresAt: refreshExpiresAt,
        rotatedFromId,
        clientLabel,
      });
    } catch (e) {
      // A concurrent refresh already rotated this session: treat as reuse (the row lock above
      // makes this unlikely, the unique index makes it impossible to rotate twice).
      if (isUniqueViolation(e, 'auth_sessions_rotated_from_unique')) throw unauthorized();
      throw e;
    }
    const access = await this.tokens.issueAccessToken({ userId, sessionId }, now);
    return {
      accessToken: access.token,
      accessTokenExpiresAt: access.expiresAt.toISOString(),
      refreshToken,
      refreshTokenExpiresAt: refreshExpiresAt.toISOString(),
    };
  }

  private async revokeFamily(tx: Tx, sessionId: string, now: Date): Promise<void> {
    await tx.execute(sql`
      WITH RECURSIVE up AS (
        SELECT id, rotated_from_id FROM auth_sessions WHERE id = ${sessionId}
        UNION ALL
        SELECT s.id, s.rotated_from_id FROM auth_sessions s JOIN up ON s.id = up.rotated_from_id
      ),
      down AS (
        SELECT id FROM up WHERE rotated_from_id IS NULL
        UNION ALL
        SELECT s.id FROM auth_sessions s JOIN down ON s.rotated_from_id = down.id
      )
      UPDATE auth_sessions SET revoked_at = ${now}
      WHERE id IN (SELECT id FROM down) AND revoked_at IS NULL`);
  }
}

function higherRole(a: UserRole, b: UserRole): UserRole {
  return USER_ROLES.indexOf(a) >= USER_ROLES.indexOf(b) ? a : b;
}

function isUniqueViolation(e: unknown, constraint: string): boolean {
  const err = (e as { cause?: unknown })?.cause ?? e;
  return (
    typeof err === 'object' &&
    err !== null &&
    (err as { code?: string }).code === '23505' &&
    (err as { constraint?: string }).constraint === constraint
  );
}
