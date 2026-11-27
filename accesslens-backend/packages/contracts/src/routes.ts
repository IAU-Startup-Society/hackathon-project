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
  // Phase 04 — capture (07 §4.3, §4.5) and tours (07 §4.9)
  createPlace: { method: 'POST', path: '/v1/places', auth: 'bearer' },
  listCheckpoints: { method: 'GET', path: '/v1/places/{placeId}/checkpoints', auth: 'bearer' },
  createCheckpoint: { method: 'POST', path: '/v1/places/{placeId}/checkpoints', auth: 'bearer' },
  listConnections: { method: 'GET', path: '/v1/places/{placeId}/connections', auth: 'bearer' },
  createConnection: { method: 'POST', path: '/v1/places/{placeId}/connections', auth: 'bearer' },
  listPlaceTours: { method: 'GET', path: '/v1/places/{placeId}/tours', auth: 'bearer' },
  getTour: { method: 'GET', path: '/v1/tours/{tourId}', auth: 'bearer' },
  createTour: { method: 'POST', path: '/v1/tours', auth: 'bearer' },
  createTourNode: { method: 'POST', path: '/v1/tours/{tourId}/nodes', auth: 'bearer' },
  createTourLink: { method: 'POST', path: '/v1/tours/{tourId}/links', auth: 'bearer' },
  createTourHotspot: { method: 'POST', path: '/v1/tours/{tourId}/hotspots', auth: 'bearer' },
  publishTour: { method: 'POST', path: '/v1/tours/{tourId}/publish', auth: 'bearer' },
  createUpload: { method: 'POST', path: '/v1/media/uploads', auth: 'bearer' },
  completeUpload: { method: 'POST', path: '/v1/media/{mediaId}/complete', auth: 'bearer' },
  // Phase 02 — scans, review, anchors, publish (07 §4.6, §4.7)
  getScan: { method: 'GET', path: '/v1/scans/{scanId}', auth: 'bearer' },
  deleteScan: { method: 'DELETE', path: '/v1/scans/{scanId}', auth: 'bearer' },
  createManualObservation: { method: 'POST', path: '/v1/scans/{scanId}/observations', auth: 'bearer' },
  publishScan: { method: 'POST', path: '/v1/scans/{scanId}/publish', auth: 'bearer' },
  reviewObservation: { method: 'PATCH', path: '/v1/observations/{observationId}', auth: 'bearer' },
  recordObservationAnchor: { method: 'POST', path: '/v1/observations/{observationId}/anchors', auth: 'bearer' },
  // Measurements (P04-T10) and verifications (P03-T11) on an observation (07 §4.7)
  createMeasurement: { method: 'POST', path: '/v1/observations/{observationId}/measurements', auth: 'bearer' },
  createVerification: { method: 'POST', path: '/v1/observations/{observationId}/verifications', auth: 'bearer' },
  // Phase 03 — catalog, personal suitability, search (07 §4.2–4.4)
  getCatalog: { method: 'GET', path: '/v1/catalog', auth: 'bearer' },
  queryPlaces: { method: 'POST', path: '/v1/places/query', auth: 'bearer' },
  searchPlaces: { method: 'GET', path: '/v1/places/search', auth: 'bearer' },
  evaluateSuitability: { method: 'POST', path: '/v1/suitability/evaluate', auth: 'bearer' },
  listPlaceReviews: { method: 'GET', path: '/v1/places/{placeId}/reviews', auth: 'bearer' },
  putMyReview: { method: 'PUT', path: '/v1/places/{placeId}/reviews/me', auth: 'bearer' },
  // Phase 05 — linear chain view (P05-T06)
  getPlaceChain: { method: 'GET', path: '/v1/places/{placeId}/chain', auth: 'bearer' },
  // Indoor spatial platform — AccessGraph, AccessPath, reports (docs/indoor-platform/04)
  getPlaceGraph: { method: 'GET', path: '/v1/places/{placeId}/graph', auth: 'bearer' },
  listGraphVersions: { method: 'GET', path: '/v1/places/{placeId}/graph/versions', auth: 'bearer' },
  publishGraph: { method: 'POST', path: '/v1/places/{placeId}/graph/publish', auth: 'bearer' },
  planRoute: { method: 'POST', path: '/v1/places/{placeId}/routes', auth: 'bearer' },
  listConnectionEvidence: { method: 'GET', path: '/v1/places/{placeId}/connections/{connectionId}/evidence', auth: 'bearer' },
  addConnectionEvidence: { method: 'POST', path: '/v1/places/{placeId}/connections/{connectionId}/evidence', auth: 'bearer' },
  listPlaceReports: { method: 'GET', path: '/v1/places/{placeId}/reports', auth: 'bearer' },
  createPlaceReport: { method: 'POST', path: '/v1/places/{placeId}/reports', auth: 'bearer' },
  reviewReport: { method: 'POST', path: '/v1/reports/{reportId}/review', auth: 'bearer' },
  // Live 2.0 — stateless live semantic analysis (docs/live-2/04)
  analyzeLiveFrame: { method: 'POST', path: '/v1/live/frames', auth: 'bearer' },
} as const satisfies Record<
  string,
  { method: 'GET' | 'POST' | 'PATCH' | 'PUT' | 'DELETE'; path: `/v1/${string}`; auth: 'none' | 'bearer' }
>;

export type OperationId = keyof typeof ROUTES;
