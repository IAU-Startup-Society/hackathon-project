import type { UserRole } from '@accesslens/contracts';
import type { AuthUser } from '../auth/auth-user.js';
import { ProblemException } from '../common/problem/problem.js';

/** Roles that may create places, checkpoints, connections and tours (07 §3.2). */
export const CONTRIBUTOR_ROLES: readonly UserRole[] = ['contributor', 'verifier', 'moderator', 'admin'];

export function requireContributor(user: AuthUser): void {
  if (!CONTRIBUTOR_ROLES.includes(user.role)) {
    throw new ProblemException('forbidden', 'Only contributors can do this. Redeem an invite code first.');
  }
}
