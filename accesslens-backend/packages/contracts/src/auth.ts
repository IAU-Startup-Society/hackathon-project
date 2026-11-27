import { z } from 'zod';
import { Timestamp, Uuid } from './common.js';
import { UserKind, UserRole } from './registry.js';

/** Pseudonymous public handle, e.g. `kampus-gonullu-17` (06 §4.1). */
export const DisplayHandle = z
  .string()
  .min(3)
  .max(32)
  .regex(/^[a-z0-9](?:[a-z0-9-]*[a-z0-9])?$/, 'lowercase letters, digits and inner hyphens only');

export const User = z.object({
  id: Uuid,
  kind: UserKind,
  role: UserRole,
  /** `null` until the user redeems an invite and picks a handle. */
  displayHandle: z.string().nullable(),
}).meta({ id: 'User' });
export type User = z.infer<typeof User>;

// POST /v1/auth/guest
export const CreateGuestSessionRequest = z.object({
  /** Free-form client label such as `iOS 1.0 (12)`; no device identifiers. */
  clientLabel: z.string().min(1).max(64).optional(),
}).meta({ id: 'CreateGuestSessionRequest' });
export type CreateGuestSessionRequest = z.infer<typeof CreateGuestSessionRequest>;

export const TokenPair = z.object({
  /** JWT, 15 minutes. Sent as `Authorization: Bearer <accessToken>`. */
  accessToken: z.string(),
  accessTokenExpiresAt: Timestamp,
  /** Opaque, rotating, 30 days. Store in the Keychain; never log. */
  refreshToken: z.string(),
  refreshTokenExpiresAt: Timestamp,
}).meta({ id: 'TokenPair' });
export type TokenPair = z.infer<typeof TokenPair>;

export const GuestSession = TokenPair.extend({
  user: User,
}).meta({ id: 'GuestSession' });
export type GuestSession = z.infer<typeof GuestSession>;

// POST /v1/auth/refresh
export const RefreshSessionRequest = z.object({
  refreshToken: z.string().min(1).max(512),
}).meta({ id: 'RefreshSessionRequest' });
export type RefreshSessionRequest = z.infer<typeof RefreshSessionRequest>;

// POST /v1/auth/invite/redeem
export const RedeemInviteRequest = z.object({
  code: z.string().min(4).max(64),
  displayHandle: DisplayHandle,
}).meta({ id: 'RedeemInviteRequest' });
export type RedeemInviteRequest = z.infer<typeof RedeemInviteRequest>;

export const RedeemInviteResponse = z.object({
  user: User,
}).meta({ id: 'RedeemInviteResponse' });
export type RedeemInviteResponse = z.infer<typeof RedeemInviteResponse>;
