# 02 — Product Requirements (PRD)

> **Status:** proposed (planning) · **Last updated:** 2026-11-27
> **Owns:** personas, use cases, functional requirements with priorities and acceptance criteria, non-functional requirements, non-goals and product success metrics.
> **Related:** [00 Executive summary](00-executive-summary.md) (thesis, SDG traceability) · [01 Research](01-research.md) (evidence) · [04 UX](04-ux-and-design-system.md) · [12 Roadmap](12-roadmap.md) (feature-to-phase matrix) · [13 Hackathon execution](13-hackathon-execution.md) (P0/P1/P2 cut lines).

Priorities: **P0** = must work in the hackathon demo; **P1** = hackathon stretch; **P2** = after the hackathon (phase given). Requirement IDs are stable and referenced from phase files.

---

## 1. Problem statement

A place can be labelled "wheelchair accessible" and still have a steep ramp, a narrow restroom door, a broken elevator or a blocked corridor. Accessibility is (a) **personal**: what works depends on each person's functional needs, not on a disability category; (b) **a chain**: an accessible entrance does not make the whole visit accessible; and (c) **perishable**: temporary obstructions and broken elevators change week to week. People with mobility needs lack trustworthy, specific, current information before they leave home; contributors lack a low-friction way to record evidence; institutions lack structured evidence to prioritise fixes. Evidence for these claims is collected in [01 Research §3](01-research.md#3-user-needs-evidence).

## 2. Personas (hypotheses to validate)

Personas are fictional and describe functional needs, goals and contexts. They are working hypotheses to test in co-design sessions ([15 §3](15-business-and-impact.md#3-participatory-design-and-validation)), not research findings.

| Persona | Context | Functional needs (examples) | Goal | Today's workaround |
|---|---|---|---|---|
| **Elif**, 21, student, manual wheelchair user | Attends lectures in several campus buildings | Step-free entry, door ≥ her chair width + hands, working elevator, accessible restroom near classrooms | Know before going which entrance and route work, and whether the restroom is usable | Asks friends, calls the faculty, arrives early to scout |
| **Murat**, 68, uses a rollator, limited stamina | Visits a campus public library and events | No more than 0 steps with the rollator, seating to rest, firm surfaces | Avoid long detours and places without rest spots | Avoids unfamiliar venues |
| **Zeynep**, 34, parent with a stroller | Campus events with her toddler | Step-free route, elevator, wide enough doors | Plan a day without carrying the stroller up stairs | Trial and error |
| **Can**, 25, temporary crutches after surgery | Six weeks of reduced mobility | Handrails on both sides, few steps, seating | Get to class without exhausting detours | Asks for help, misses classes |
| **Deniz**, 20, student volunteer | Joins a campus accessibility mapping day | Clear capture steps, quick confirmation, visible impact | Contribute trustworthy data efficiently | Paper forms or nothing |
| **Facilities or disability-unit coordinator** | University staff responsible for barrier removal | Structured, dated evidence with location and photos | Prioritise and document fixes | Scattered emails and complaints |

## 3. Use cases

| ID | Use case | Primary persona | Priority |
|---|---|---|---|
| UC-01 | Find places nearby and see, for my needs, which are suitable, unknown or a barrier | Elif, Murat | P0 |
| UC-02 | Open a place and understand why it suits or does not suit me, with evidence and dates | Elif | P0 |
| UC-03 | Switch between needs profiles (mine, a relative's) and see results change transparently | Murat's carer, demo | P0 |
| UC-04 | Look inside a venue remotely and inspect accessibility points before visiting | Elif, Zeynep | P0 (photo walkthrough), P1 (360°) |
| UC-05 | On site, point the camera at an entrance and get suggested accessibility features anchored in view | Deniz | P0 |
| UC-06 | Confirm or correct suggestions, add a measurement, and publish them to the right place and checkpoint | Deniz | P0 (confirm + publish), P1 (measurements) |
| UC-07 | See the whole visit as a chain (entrance → elevator → room → restroom) and where information is missing | Elif | P1 |
| UC-08 | Turn a confirmed barrier into a shareable improvement report | Deniz, coordinator | P1 |
| UC-09 | See what my contributions changed (counts, confirmations, resolved barriers) | Deniz | P1 |
| UC-10 | Confirm information is still accurate or flag it as outdated | Any contributor | P1 |
| UC-11 | Write a structured review of my visit experience | Murat | P1 |
| UC-12 | Track a reported barrier through to verified resolution | Coordinator | P2 (Phase 06) |
| UC-13 | Institution dashboard of barriers and coverage for its buildings | Coordinator | P2 (Phase 08) |

## 4. Functional requirements

Acceptance criteria are written so that a phase can be verified. "Shown" always means visible **and** announced to VoiceOver where relevant.

### 4.1 AccessLens AR (Lens)

| ID | Requirement | Priority | Acceptance criteria |
|---|---|---|---|
| FR-LENS-01 | Live camera with world tracking and visible tracking state | P0 | On a supported device the camera is live within 2 s; limited tracking shows coaching; the state chip reflects ARKit's tracking state |
| FR-LENS-02 | Analyze the current keyframe on user request | P0 | Tapping Analyze uploads one keyframe (≤ 1536 px, no metadata) and shows results without freezing the camera; at most one analysis in flight |
| FR-LENS-03 | Findings list for every analysis | P0 | Every suggestion appears in the tray with feature, attributes, limitations and state; works fully with VoiceOver |
| FR-LENS-04 | Automatic world anchoring when evidence supports it | P0 (≥ 1 real anchored marker in the demo) | When a region hint exists and a raycast or depth sample succeeds from the keyframe pose under normal tracking, a marker is anchored on the feature; otherwise no marker is invented |
| FR-LENS-05 | Tap-to-place fallback | P0 | An unplaced finding can be placed by tapping a surface or with "Place at centre"; the method is recorded |
| FR-LENS-06 | Confirm, correct, reject | P0 | Each action changes the suggestion's state on the server; rejected suggestions disappear from AR |
| FR-LENS-07 | Personal relevance hints | P1 | With a profile, markers show deterministic tentative hints ("Possible barrier for you") derived from the profile; never "safe" or "clear" |
| FR-LENS-08 | Photo mode (no AR) | P0 | Devices without AR, or users who choose it, can analyze a photo and review findings drawn on the 2D image |
| FR-LENS-09 | Consent and safety | P0 | Cloud analysis requires explicit opt-in before the first upload; the safety statement is shown on first use; declining leaves manual mode working |
| FR-LENS-10 | On-device face blurring before upload | P1 | Detected faces are blurred in the uploaded keyframe; the redaction state is recorded |
| FR-LENS-11 | Automatic periodic analysis (throttled) | P2 (Phase 06/07) | At most one request per N seconds and only on scene change; off by default; respects battery and thermal state |
| FR-LENS-12 | On-device detection model | P2 (Phase 07) | Only after a model with suitable classes and licence is evaluated on our dataset |

### 4.2 AccessMap (Explore and place detail)

| ID | Requirement | Priority | Acceptance criteria |
|---|---|---|---|
| FR-MAP-01 | Native map of AccessLens places with personal status pins | P0 | Pins load for the viewport; each shows status glyph + colour; `NO_DATA` and `CANNOT_CONFIRM` are visually distinct from `BARRIER` |
| FR-MAP-02 | List alternative | P0 | Same places, sorted by distance, with status and main reason |
| FR-MAP-03 | Search AccessLens places by name | P0 | Results within 1 s on the demo dataset |
| FR-MAP-04 | Filters (category, meets my must-haves, has tour, needs info) | P1 | Filters combine; empty states explain |
| FR-MAP-05 | Place detail: facts by checkpoint with evidence, tier, date, provenance | P0 | Every fact shows tier and date; photos open full screen; sources listed |
| FR-MAP-06 | Personal result with reasons and coverage | P0 | Matches the engine output for the active profile; reasons grouped by importance; unknowns offer a contribution action |
| FR-MAP-07 | Current location with permission | P0 | Works with precise or approximate location; denied → default campus view with banner |
| FR-MAP-08 | Add a place (contributor), optionally linked to an Apple Maps place | P0 | Creates a place with app-owned ID and the external reference stored separately; duplicate warning within 75 m |
| FR-MAP-09 | Structured reviews | P1 | One review per user per place; shown apart from verified facts |
| FR-MAP-10 | Confirm still accurate / flag outdated | P1 | Creates a verification; stale facts show a revalidation prompt |

### 4.3 AccessDNA (needs profiles)

| ID | Requirement | Priority | Acceptance criteria |
|---|---|---|---|
| FR-DNA-01 | Templates as editable starting points | P0 | Seven templates + custom; every setting editable before saving |
| FR-DNA-02 | Profile editor for importance and parameters | P0 | All catalog v1 requirements editable; units shown; reference values labelled with jurisdiction |
| FR-DNA-03 | Several profiles and quick switching | P0 | Switching updates map pins and the place result within 1 s on the demo dataset |
| FR-DNA-04 | On-device storage by default | P0 | Profile never stored server-side without opt-in sync (none in the MVP); not written to logs |
| FR-DNA-05 | Deterministic evaluation | P0 | Engine fixtures pass ([08 §12](08-accessibility-engine.md#12-fixtures-and-expected-results)) |
| FR-DNA-06 | Optional server sync | P2 (Phase 06) | Explicit consent; deletable |

### 4.4 AccessView (tours)

| ID | Requirement | Priority | Acceptance criteria |
|---|---|---|---|
| FR-VIEW-01 | Connected photo walkthrough of one real pilot venue (≥ 3 stops) | P0 | Real photos taken with permission; labelled "Photo walkthrough"; links move between stops |
| FR-VIEW-02 | Hotspots linked to published observations | P0 | Each hotspot opens the same observation record shown on the place page |
| FR-VIEW-03 | Text tour for screen readers | P0 | Every stop, hotspot and exit available as a list |
| FR-VIEW-04 | 360° equirectangular viewer with yaw/pitch hotspots | P1 (needs a 360° camera or other spherical capture) | Drag, pinch and button controls; optional gyro; hotspots stay attached to their yaw/pitch |
| FR-VIEW-05 | In-app tour authoring | P2 (Phase 06) | Contributors create nodes, links and hotspots on the device |
| FR-VIEW-06 | 3D digital twin | P2 (Phase 07) | Only with validated capture; labelled with its method and limits |

### 4.5 AccessCapture and AccessChain

| ID | Requirement | Priority | Acceptance criteria |
|---|---|---|---|
| FR-CAP-01 | Save findings to a place and checkpoint | P0 | Observations stored with place, checkpoint and floor |
| FR-CAP-02 | Step-free question at entrances | P0 | The answer creates a human-origin `entrance` observation |
| FR-CAP-03 | Manual measurements with method, unit, uncertainty | P1 | Stored as measurements; used by the engine only for allowed methods |
| FR-CAP-04 | Publish with attestations (contributor role) | P0 | Constraint-backed: unconfirmed suggestions cannot be published |
| FR-CAP-05 | Contributor invite codes | P0 | Upgrades a guest session; codes expire and are hashed |
| FR-CAP-06 | Connect checkpoints (mode, direction) | P1 | Connections stored; never inferred from tour links |
| FR-CHAIN-01 | Per-checkpoint results on place detail | P0 | Results name their checkpoint |
| FR-CHAIN-02 | Linear chain view entrance → destination | P1 | Path found over connections; unknown links shown as unknown |
| FR-CHAIN-03 | Alternative-path evaluation | P2 (Phase 08) | Best path chosen by the engine's lexicographic rule |

### 4.6 AccessReport and AccessImpact

| ID | Requirement | Priority | Acceptance criteria |
|---|---|---|---|
| FR-REP-01 | Create a report from barrier observations | P1 | Category, location, evidence, date, template impact text, curated mitigations, optional responsible party |
| FR-REP-02 | Share as PDF or text | P1 | Export includes the "community observation, not an inspection" footer; no ticket numbers |
| FR-REP-03 | Status tracking with before/after evidence | P2 (Phase 06) | "Resolved" requires after-evidence and verification |
| FR-IMP-01 | Personal and community activity counts | P1 | Counts from deduplicated events; each has a definition |
| FR-IMP-02 | Outcome metric: barriers resolved with evidence | P2 (Phase 06) | Only verified resolutions count |

## 5. Non-functional requirements

| ID | Area | Requirement |
|---|---|---|
| NFR-A11Y-01 | Accessibility | Meets the app accessibility requirements in [04 §8](04-ux-and-design-system.md#8-accessibility-requirements-for-the-app-itself) for every P0 screen |
| NFR-A11Y-02 | Accessibility | No core information requires AR, the map, colour perception, or precise gestures |
| NFR-PRIV-01 | Privacy | Profiles on device by default; images uploaded only on explicit action; unpublished captures private and deleted 7 days after last activity ([10](10-security-privacy-and-trust.md)) |
| NFR-PRIV-02 | Privacy | No continuous camera feed is uploaded or retained |
| NFR-PRIV-03 | Privacy | Cloud AI processing disclosed and consented to before first use |
| NFR-SEC-01 | Security | No provider credentials in the app binary; all secrets server-side |
| NFR-SEC-02 | Security | Authorization enforced server-side for every object; private objects return 404 to others |
| NFR-SEC-03 | Security | Uploads validated by content, size and pixel count; metadata stripped before storage |
| NFR-PERF-01 | Performance | Targets in [11 §7](11-testing-and-evaluation.md#7-prototype-acceptance-targets) |
| NFR-REL-01 | Reliability | Every network failure has a recoverable state; manual entry works when AI is unavailable |
| NFR-L10N-01 | Localization | English and Turkish for all P0 strings; codes, not prose, from the API |
| NFR-SAFE-01 | Safety | Never states that a path is safe or clear; informational-aid statement shown; stationary use encouraged ([10 §8](10-security-privacy-and-trust.md#8-safety-boundary)) |
| NFR-HON-01 | Honesty | Fixture data, recorded results and AI suggestions are labelled wherever shown |
| NFR-PORT-01 | Portability | The API is client-agnostic (OpenAPI 3.0.3, moving to 3.1 when the tooling allows) so Android and web clients can be added |
| NFR-COST-01 | Cost | Per-user and global AI spend caps enforced server-side |

## 6. Non-goals (now)

- Turn-by-turn accessible routing or outdoor route planning (no reliable segment data yet).
- Obstacle detection, collision warnings or any safety-critical guidance.
- Compliance certification or official audits.
- Automatic submission to municipalities or official ticket systems.
- Training a custom detection model during the hackathon.
- Photorealistic 3D reconstruction during the hackathon.
- Coverage outside the pilot area; no claim that every venue has data.
- Blind and low-vision navigation features (an important adjacent need, but a different product problem; see [01 §2](01-research.md#2-competitive-landscape)).

## 7. Product success metrics

| Stage | Metric | Notes |
|---|---|---|
| Hackathon | The P0 flow runs live on a real iPhone at a real permitted location, twice in a row | Binary; recorded in STATUS.md |
| Pilot (Phase 08) | Share of target campus buildings with ≥ 80 % evidence coverage for the five most common must-haves | Coverage from engine output |
| Pilot | Median age of evidence for structural facts; share of stale facts revalidated | Data freshness |
| Pilot | Suggestion correction rate and manual additions per analysis | AI usefulness |
| Pilot | Barriers reported → acknowledged → resolved with evidence | Outcome, not activity |
| Pilot | Planning confidence before a visit and "unexpected barrier" incidents, via survey of participants with mobility needs | Needs ethics approval and consent ([15 §3](15-business-and-impact.md#3-participatory-design-and-validation)) |
