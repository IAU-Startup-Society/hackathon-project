# @accesslens/contracts

> **Contract v0 — frozen 2026-11-27.** Changes after this date are **additive only** (new endpoints, new optional fields, new enum values announced in advance) and are announced to the team before merging. Breaking changes need `/v2` ([07 §2](../../../docs/accesslens/07-api-and-ai-contracts.md#2-conventions)).

zod 4 schemas for every request and response, the enum registries shared with the database CHECK constraints, and the exported OpenAPI 3.0.3 document [`openapi.json`](openapi.json) that the iOS app turns into a Swift client with Apple's Swift OpenAPI Generator.

## Workflow

1. Edit the schemas in `src/` (`registry.ts`, `common.ts`, `auth.ts`, `places.ts`, `health.ts`, `analysis.ts`, `routes.ts`; the document itself is assembled in `openapi.ts`).
2. `pnpm --filter @accesslens/contracts export:openapi` — rewrites `openapi.json` (deterministic).
3. `pnpm --filter @accesslens/contracts test` — fails if `openapi.json` is stale, plus schema tests. `check:openapi` does only the staleness check.
4. Commit `src/` and `openapi.json` together. The iOS app consumes `openapi.json` as a file.

Other scripts: `build` (tsc → `dist/`, needed before the API imports the package), `typecheck`.

## Using it from the API

```ts
import { ListPlacesQuery, parseBbox, PlaceList, ROUTES, PROBLEM_CODE_INFO } from '@accesslens/contracts';
```

- The package resolves to `dist/` (`dist/` is git-ignored): run `pnpm --filter @accesslens/contracts build` (or `pnpm -r build`, which builds packages before the API) before starting or testing the API.
- `@accesslens/contracts/openapi` exports `buildOpenApiDocument()`; it is not loaded by the root entry, so the API runtime does not pull in the generator.
- Component names come from zod's native `.meta({ id })`. Do **not** call `.nullable()` on a schema that has an `id` — zod-to-openapi 9.1 then marks the shared component itself nullable. Use the inline nullable variants (`NullableLatLon`, `NullableRegionHint`) or a fresh `z.enum(...)`. A test guards this.

## Endpoints in v0

All paths include `/v1`. "Public" endpoints need no bearer token; all others need `Authorization: Bearer <accessToken>`.

| operationId | Method and path | Auth | Success | Body / query |
|---|---|---|---|---|
| `getHealth` | `GET /v1/health` | public | `200 HealthResponse` | — |
| `getReadiness` | `GET /v1/ready` | public | `200 ReadinessResponse` (`503` same body when not ready) | — |
| `createGuestSession` | `POST /v1/auth/guest` | public | `201 GuestSession` | optional `CreateGuestSessionRequest` |
| `refreshSession` | `POST /v1/auth/refresh` | public (refresh token in body) | `200 TokenPair` | `RefreshSessionRequest` |
| `redeemInvite` | `POST /v1/auth/invite/redeem` | bearer | `200 RedeemInviteResponse` | `RedeemInviteRequest` (unknown/expired code → `404 not_found`, handle taken → `409 conflict`) |
| `getMe` | `GET /v1/me` | bearer | `200 User` | — |
| `listPlaces` | `GET /v1/places` | bearer | `200 PlaceList` | `?bbox=minLon,minLat,maxLon,maxLat` (**longitude first**), `category?`, `limit?` (1–500, default 200) |
| `getPlace` | `GET /v1/places/{placeId}` | bearer | `200 PlaceDetail` | — |
| `createScan` | `POST /v1/scans` | bearer | `201 ScanCreated` | `CreateScanRequest` |
| `analyzeFrame` | `POST /v1/scans/{scanId}/frames` | bearer | `200 KeyframeAnalysisResponse` | multipart: `image` (JPEG ≤ 1.5 MB, ≤ 2048 px) + `meta` (`FrameMeta` JSON) |

Every error is RFC 9457 `application/problem+json` (`ProblemDetails`: `type`, `title`, `status`, `code`, `retryable`, `requestId`, optional `detail`, `instance`, `errors[]` with JSON pointers). Codes and HTTP statuses: `PROBLEM_CODES` / `PROBLEM_CODE_INFO` (07 §6). Every response carries `X-Request-Id`.

Every place and checkpoint carries `isFixture`; clients label fixture data "Demo fixture". The fixture analysis provider returns `provider: "fixture"` and `isFixture: true`.

## Analysis contract v0

- `KeyframeAnalysisResponse`: `frameId`, `analysisId`, `status`, `provider`, `model`, `promptVersion` (`kf-2026.11-1`), `schemaVersion` (`1.0`), `isFixture`, `latencyMs`, `sceneType`, `sceneQuality`, `observations[]`, `notSeenInFrame[]` (server-computed, never proof of absence), `notices[]`.
- `SuggestedObservation`: `id`, `featureType`, `visibility` (`clearly_visible`/`partially_visible`/`uncertain`), `regionHint` (`{ space: "normalized_oriented_image", bbox: [x0, y0, x1, y1] }` in 0…1 of the uploaded upright image, or `null`), `attributes` (only the documented visual attributes; no measurements), `limitations[]`, `origin`, `reviewState`, `publicationState` (`private` for suggestions).
- `KeyframeAnalysisV1` (server-internal, strict): the canonical provider output of 07 §5.3; provider adapters must produce it. Examples: [`examples/`](examples/).

## Deviations from 07 recorded here (to be mirrored in the docs)

| # | Change | Reason |
|---|---|---|
| D1 | The observation's publication field is `publicationState` (`private`/`published`/`hidden`), not a second `visibility` key | 07 §4.6's example used `visibility` twice (feature visibility and publication); JSON cannot carry both |
| D2 | `TokenPair` and `GuestSession` also return `refreshTokenExpiresAt` | Lets the client know when a new guest session is needed |
| D3 | `POST /v1/auth/guest` accepts an optional `clientLabel` | Fills `auth_sessions.client_label` (06 §4.1) |
| D4 | `POST /v1/auth/refresh` needs no bearer token | The access token is usually expired when refreshing |
| D5 | `ProblemDetails.code` is a plain string (known values in `PROBLEM_CODES`) | New error codes must not break older clients |
| D6 | Other enums are closed in the generated Swift client | Swift OpenAPI Generator emits strict enums; adding a value requires an app rebuild during the hackathon. Revisit (open-enum pattern) before any public release |
| D7 | `GET /v1/ready` returns `{ status, checks: { database, storage, aiProvider }, aiProviderId }`; `503` when not ready | 07 §4.9 named the checks but not the shape |
| D8 | `PlaceDetail` v0 is minimal: place, floors, checkpoints, evidence counts (zero until Phase 02), `hasTour`, `lastUpdatedAt`, `isFixture` | Observations, media, tours, reviews and sources are added additively in Phases 02–04 |

## Swift OpenAPI Generator check (P01-T05)

Verified 2026-11-27 with Xcode 26.4 / Swift 6.3 in a throwaway package: `swift-openapi-generator` **1.14.4**, `swift-openapi-runtime` **1.13.4**, `swift-openapi-urlsession` **1.4.0**; `openapi-generator-config.yaml`:

```yaml
generate:
  - types
  - client
accessModifier: public
namingStrategy: idiomatic
```

The client built without generator diagnostics (only Swift 6.3 "public import … not used" warnings inside generated files), and Swift tests decoded the example analysis response and a place detail with `null` fields and an unknown extra key. Client notes:

- Configure `Configuration(dateTranscoder: .iso8601WithFractionalSeconds)` — the API emits millisecond timestamps.
- Add the bearer token with a `ClientMiddleware` (the generator ignores `securitySchemes`).
- Nullable fields are Swift optionals; nullable attribute enums are nested types such as `Components.Schemas.FeatureAttributes.HandrailLeftPayload`.
- Multipart body: `.multipartForm([.image(.init(payload: .init(body: HTTPBody(jpeg)))), .meta(.init(payload: .init(body: meta)))])`.
