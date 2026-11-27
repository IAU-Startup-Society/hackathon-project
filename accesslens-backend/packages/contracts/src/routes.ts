/**
 * Route table for contract v0. Paths use OpenAPI `{param}` syntax and include the `/v1` prefix.
 * `auth: 'bearer'` routes require `Authorization: Bearer <accessToken>`; `'none'` routes are public.
 */
export const API_PREFIX = '/v1';

export const ROUTES = {
  getHealth: { method: 'GET', path: '/v1/health', auth: 'none' },
  getReadiness: { method: 'GET', path: '/v1/ready', auth: 'none' },
  createGuestSession: { method: 'POST', path: '/v1/auth/guest', auth: 'none' },
  refreshSession: { method: 'POST', path: '/v1/auth/refresh', auth: 'none' },
  redeemInvite: { method: 'POST', path: '/v1/auth/invite/redeem', auth: 'bearer' },
  getMe: { method: 'GET', path: '/v1/me', auth: 'bearer' },
  listPlaces: { method: 'GET', path: '/v1/places', auth: 'bearer' },
  getPlace: { method: 'GET', path: '/v1/places/{placeId}', auth: 'bearer' },
  createScan: { method: 'POST', path: '/v1/scans', auth: 'bearer' },
  analyzeFrame: { method: 'POST', path: '/v1/scans/{scanId}/frames', auth: 'bearer' },
} as const satisfies Record<string, { method: 'GET' | 'POST'; path: `/v1/${string}`; auth: 'none' | 'bearer' }>;

export type OperationId = keyof typeof ROUTES;
