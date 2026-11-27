# 08 — Accessibility Engine (AccessDNA)

> **Status:** proposed specification (planning, not implemented) · **Last updated:** 2026-11-27
> **Owns:** the requirement catalog, profile templates, fact resolution, deterministic evaluation, suitability statuses, coverage, and engine fixtures.
> **Depends on:** [06 Data model](06-data-model.md) (observations, measurements, verifications) · [07 API & AI contracts](07-api-and-ai-contracts.md) (suitability endpoints).
> **Built in:** [Phase 03](phases/phase-03-map-and-personalization.md). Chain evaluation is extended in [Phase 05](phases/phase-05-hackathon-integration.md) (linear chain, P1) and [Phase 08](phases/phase-08-scale-and-pilots.md) (graph).

---

## 1. Rules that cannot be broken

1. **Deterministic and explainable.** The same facts, profile, catalog version, engine version and `asOf` timestamp always produce the same result. No LLM is involved in evaluation or in explanation text: explanations are localized templates filled with values.
2. **Facts and suitability are separate.** A place page always shows the general facts (what was observed, by whom, when) next to the personal result. One never replaces the other.
3. **Unknown is a first-class state.** Missing, stale, borderline or conflicting evidence is never counted as a pass or a fail.
4. **A critical failure overrides everything favourable.** A critical unknown or conflict prevents any unqualified "meets your needs" claim.
5. **No compliance claims.** Thresholds belong to the user. Reference values from standards are shown only as labelled references with their jurisdiction ([01 Research §5](01-research.md#5-accessibility-measurement-standards-and-legal-context)).
6. **Unconfirmed AI suggestions never count as evidence.** Only observations a human has confirmed or entered enter the engine ([§6.1](#61-which-evidence-is-eligible)).
7. **No single 0–100 "accessibility score" in the MVP.** See [ADR-006](17-decisions-and-open-questions.md#adr-006--no-single-numeric-accessibility-score-in-the-mvp). The MVP shows a status, the reasons, and an evidence-coverage indicator.
8. **Profiles describe functional needs only.** No diagnosis or disability category is asked for or stored. Templates are editable starting points and say so.

## 2. Vocabulary

| Term | Meaning |
|---|---|
| **Observation** | A recorded claim about one feature at a place/checkpoint (for example "stairs, 4 steps, handrail on one side"), with origin, review state, verification level, time and evidence. See [06 §4.6](06-data-model.md#46-observations-and-measurements). |
| **Measurement** | A numeric value attached to an observation, with quantity, unit, method and uncertainty. |
| **Fact** | A resolved property of a checkpoint or place (for example `entrance.steps.count = 4`), computed from eligible observations. Facts carry their evidence tier, sources and freshness. |
| **Requirement** | A catalog item that turns facts into a per-user result (for example "R01 steps I can manage at the entrance"). |
| **Requirement setting** | The user's importance (`critical`, `important`, `preferred`, `off`) and parameters (for example `maxSteps = 0`) for a requirement. |
| **Requirement result** | `satisfied`, `not_satisfied`, `unknown`, `conflicting` or `not_applicable`, plus a reason code, the facts used and evidence references. |
| **Suitability status** | The overall personal status for a place (see [§7.4](#74-overall-status-precedence)). |
| **Coverage** | How much of the user's applicable needs the available evidence can answer ([§8](#8-coverage-and-the-optional-preference-match)). |

User-facing names for importance levels (EN / TR):

| Level | EN label | TR label | Effect |
|---|---|---|---|
| `critical` | Must-have | Olmazsa olmaz | Failure → barrier; unknown/conflict → cannot confirm |
| `important` | Important | Önemli | Failure → "gaps"; unknown is listed |
| `preferred` | Nice to have | Olsa iyi olur | Listed only; never changes the status |
| `off` | Not needed | Gerekmiyor | Not evaluated |

## 3. Profile model

A profile is a set of global parameters plus one setting per catalog requirement.

```json
{
  "schemaVersion": "1.0",
  "catalogVersion": "2026.11-1",
  "templateKey": "manual_wheelchair",
  "parameters": {
    "maxSteps": 0,
    "aidClearWidthCm": 80,
    "maxRampSlopePercent": 8.33,
    "handrailSides": "any",
    "acceptedEntryDoorOperations": ["automatic_sliding", "automatic_swing", "powered_button", "manual_swing", "manual_sliding", "no_door"],
    "turningDiameterCm": 150
  },
  "settings": {
    "R01": "critical", "R02": "off", "R03": "critical", "R04": "critical", "R05": "critical",
    "R06": "critical", "R07": "important", "R08": "important", "R09": "important",
    "R10": "important", "R11": "off", "R12": "important", "R13": "preferred", "R14": "off"
  }
}
```

- **Storage:** the profile lives on the device by default (guests and signed-in users alike). It is sent with evaluation requests over TLS and is not persisted or logged by the server unless the user explicitly turns on profile sync. See [10 Security, privacy & trust §4](10-security-privacy-and-trust.md#4-personal-data-inventory-and-defaults).
- **Parameters left `null`** turn the dependent requirements into `off` until the user fills them in (for example R04/R08/R09 need `aidClearWidthCm`). The UI asks for them in plain language: "How wide is your wheelchair/walker, plus room for your hands? (cm)".
- **Multiple profiles** (for example "me", "with my father") are allowed on the device; one is active.

## 4. Requirement catalog v1 (`catalogVersion 2026.11-1`)

Scopes: **entrance** = evaluated per entrance checkpoint, then the best entrance is chosen ([§7.2](#72-scopes-and-aggregation)); **route** = checkpoints marked as the main route; **facility** = exists-at-least-one semantics; **place** = place-level facts.

| ID | Label (EN / TR) | Scope | Parameters | Facts used | Satisfied when | Not satisfied when | Not applicable when |
|---|---|---|---|---|---|---|---|
| R01 | Steps I can manage at the entrance / Girişte çıkabileceğim basamak sayısı | entrance | `maxSteps` | `entrance.step_free_route`, `entrance.steps.count` | step-free route = yes, or step count ≤ `maxSteps` | step-free route = no and step count > `maxSteps` | — |
| R02 | Handrail on entrance steps / Giriş basamaklarında tırabzan | entrance | `handrailSides` (`any`/`both`) | `entrance.steps.count`, `entrance.handrail.sides` | handrail sides meet the setting | handrail absent, or one side when `both` required | route used has no steps |
| R03 | Ramp no steeper than my limit / Rampa eğimi sınırımı aşmasın | entrance (+ route ramps) | `maxRampSlopePercent` | `ramp.slope_percent` (measurement) | measured upper bound ≤ limit | measured lower bound > limit | route used has no ramp |
| R04 | Entrance door wide enough / Giriş kapısı yeterince geniş | entrance | `aidClearWidthCm` | `entrance.door.clear_width_cm` | measured lower bound ≥ width | measured upper bound < width | no door (open archway) |
| R05 | Not a revolving-only entrance / Yalnızca döner kapılı giriş olmasın | entrance | `acceptedEntryDoorOperations` | `entrance.door.operation` | operation in accepted set | operation not accepted (for example revolving only) | — |
| R06 | Elevator to other floors / Diğer katlara asansör | place | — | `place.level_count`, `elevator.present`, `elevator.status` | multi-level and an elevator is present and not reported out of service (fresh) | multi-level and elevator confirmed absent, or out of service (newest fresh report) | place has one public level |
| R07 | Accessible restroom / Erişilebilir tuvalet | facility | — | `restroom.accessible_designated`, `place.accessible_restroom_absent` | ≥1 confirmed designated accessible restroom | a human confirmed there is none | — |
| R08 | Accessible restroom door wide enough / Erişilebilir tuvalet kapısı yeterince geniş | facility | `aidClearWidthCm` | `restroom.door.clear_width_cm` | ≥1 accessible restroom door measured ≥ width | all known accessible restroom doors measured < width | R07 is `not_satisfied` |
| R09 | Passages wide enough on the main route / Ana güzergâhta geçişler yeterince geniş | route | `aidClearWidthCm` | `passage.clear_width_cm` | every main-route passage measured ≥ width | any main-route passage measured < width | no indoor route (single-room venue marked as such) |
| R10 | No reported obstructions on the main route, recently checked / Ana güzergâhta bildirilmiş engel yok (yakın zamanda kontrol edildi) | route | — | `obstruction.active`, `route.clear_confirmed_at` | a human confirmed "route clear" within 7 days and no active obstruction | an active (unexpired) obstruction is reported | — |
| R11 | Seating to rest / Dinlenmek için oturma yeri | facility | — | `seating.present`, `place.seating_absent` | ≥1 confirmed seating area | a human confirmed there is none | — |
| R12 | Firm, even surfaces on the main route / Ana güzergâhta sağlam ve düz zemin | route | — | `surface.condition` | every main-route checkpoint has a confirmed firm/even surface | any main-route surface reported uneven, loose or damaged | — |
| R13 | Automatic or powered door / Otomatik veya butonla açılan kapı | entrance | — | `entrance.door.operation` | operation is automatic or powered | operation is manual | no door |
| R14 | Turning space in the accessible restroom / Erişilebilir tuvalette dönüş alanı | facility | `turningDiameterCm` | `restroom.turning_diameter_cm` | ≥1 accessible restroom measured ≥ diameter | all known ones measured < diameter | R07 is `not_satisfied` |

Every row not listed in "satisfied" or "not satisfied" resolves to `unknown` (no evidence, borderline measurement, stale) or `conflicting` (disagreeing evidence), with a reason code ([§7.3](#73-reason-codes)).

R10 deliberately cannot be satisfied by the *absence* of reports: "nothing reported" is not "clear". This follows the safety boundary in [10 §8](10-security-privacy-and-trust.md#8-safety-boundary).

**Planned for catalog v1.1 (not in MVP):** travel-with-assistant flag (changes accepted door operations), elevator cabin dimensions, threshold height, accessible parking, distance between rest points (needs route geometry), tactile/visual features for other access needs.

## 5. Templates (provisional starting points)

Templates only prefill settings. Users see every requirement and can change any of them before saving. The defaults below are **product hypotheses to be validated in co-design sessions** ([15 Business & impact §3](15-business-and-impact.md#3-participatory-design-and-validation)); they are not medical or regulatory guidance.

| Requirement | Manual wheelchair | Powered wheelchair | Walker / rollator | Cane | Crutches | Limited stamina / balance | Stroller | Custom |
|---|---|---|---|---|---|---|---|---|
| R01 steps (`maxSteps`) | critical (0) | critical (0) | critical (0) | off | important (user sets) | important (user sets) | critical (0) | off |
| R02 handrail | off | off | off | important (any) | important (both) | important (any) | off | off |
| R03 ramp slope | critical (8.33 %) | important (8.33 %) | preferred (8.33 %) | off | preferred | preferred | preferred | off |
| R04 entrance door width | critical (user width) | critical (user width) | important (user width) | off | off | off | important (user width) | off |
| R05 not revolving-only | critical | critical | critical | off | important | important | critical | off |
| R06 elevator | critical | critical | critical | preferred | important | important | critical | off |
| R07 accessible restroom | important | important | off | off | off | off | off | off |
| R08 restroom door width | important | important | off | off | off | off | off | off |
| R09 passage width | important | important | important | off | off | off | important | off |
| R10 obstructions checked | important | important | important | off | preferred | preferred | preferred | off |
| R11 seating | off | off | important | preferred | important | critical | off | off |
| R12 surfaces | important | important | important | important | important | important | preferred | off |
| R13 automatic door | preferred | preferred | preferred | off | preferred | preferred | preferred | off |
| R14 turning space | off | preferred (150 cm) | off | off | off | off | off | off |

- `aidClearWidthCm` starts **empty** in every template, so the width requirements stay inactive until the user enters their own width. We do not guess wheelchair widths.
- The 8.33 % prefill corresponds to a 1:12 running slope, the maximum in the 2010 US ADA Standards, and is shown with that label. Türkiye's zoning regulation instead makes the maximum depend on the ramp's rise (1:12 up to 15 cm, then 1:14, 1:16 and 1:20 above 1 m), so the reference panel shows both and says which conditions apply ([01 Research §5](01-research.md#5-accessibility-measurement-standards-and-legal-context)). The user can change the value at any time. Catalog v1.1 may add ramp rise as a measured quantity so that rise-dependent references can be displayed per ramp; the engine still compares only against the user's own limit.
- Template keys are stored only to show "based on: walker template". They are never sent to analytics as a disability category.

## 6. Fact resolution

### 6.1 Which evidence is eligible

An observation is **eligible** for evaluation only if all of these hold at `asOf`:

1. `visibility = published` and not hidden by moderation.
2. `review_state ∈ {confirmed, corrected}`. `suggested` (unreviewed AI output) and `rejected` are never eligible.
3. `origin ∈ {manual, ai_suggested (after human confirmation), venue_declared}`. `imported` observations are excluded in catalog v1 (see [ADR-011](17-decisions-and-open-questions.md#adr-011--map-and-place-data-strategy)).
4. Not superseded, and not stale: `valid_until` (if set) is after `asOf` and the freshness window for its temporal class has not passed ([§6.5](#65-freshness)).
5. Measurements are eligible only if their `method` is on the allowlist: `tape_measure`, `laser_measure`, `digital_level`, `inclinometer_app`, `venue_declared`. `visual_estimate` and AR measurements are excluded until validated in [Phase 07](phases/phase-07-advanced-spatial-intelligence.md).

### 6.2 Evidence tiers

| Tier | Name | How it is reached |
|---|---|---|
| 4 | Professionally verified | Confirmed by a user with the `verifier` role (trained auditor or facilities staff). Not used during the hackathon unless real. |
| 3 | Community corroborated | At least one independent `confirm` verification by a different user who was not part of the same scan. |
| 2 | Contributor confirmed | A human contributor confirmed, corrected or entered it. |
| 2 | Venue declared | Declared by the venue; same weight as tier 2 but always labelled "declared by venue". |
| 1 | Imported | External open data. Displayed as external information; not eligible in v1. |
| 0 | AI suggestion | Unreviewed model output. Never eligible, shown only to its capturer as "suggestion". |

### 6.3 From observations to facts

| Feature type (see [07 §5.2](07-api-and-ai-contracts.md#52-feature-type-and-attribute-registry)) | Checkpoint type | Facts produced |
|---|---|---|
| `entrance` | entrance | `entrance.step_free_route` (`yes`/`no`), `entrance.step_free_route.via` (`level`/`ramp`/`platform_lift`/`elevator`) |
| `stairs`, `step` | entrance / route | `entrance.steps.count` (or `route.steps.count`), `entrance.handrail.sides` |
| `ramp` | entrance / route | `ramp.present`; measurement `slope` → `ramp.slope_percent` |
| `door` | entrance / restroom | `*.door.operation`; measurement `clear_width` → `*.door.clear_width_cm` |
| `passage` | corridor / lobby / outdoor path | measurement `clear_width` → `passage.clear_width_cm` |
| `surface` | route | `surface.condition` (`firm_even`, `uneven`, `loose`, `damaged`) |
| `obstruction` | route | `obstruction.active` (temporary, has `valid_until`) |
| `route_check` | route | `route.clear_confirmed_at` (a human statement "I checked: no obstructions") |
| `elevator` | elevator | `elevator.present`, `elevator.status` (operational, 30-day window) |
| `accessible_restroom` | restroom | `restroom.accessible_designated`; measurements → `restroom.door.clear_width_cm`, `restroom.turning_diameter_cm` |
| `seating` | seating area / any | `seating.present` |
| `place_survey` | place | `place.level_count`, `place.accessible_restroom_absent`, `place.seating_absent` (explicit human negatives only) |

The step-free route at an entrance is always a **human answer** in the capture flow ("Is there a way in without steps here?"). The AI may suggest that a ramp is visible, but only the contributor can confirm that the ramp actually connects street level to the door.

### 6.4 Conflicts

For each fact key at a checkpoint:

1. Gather eligible observations and group them by asserted value.
2. Keep only the **highest tier** present. If every top-tier observation agrees, the fact takes that value. Lower-tier disagreement adds the note `LOWER_TIER_DISAGREEMENT`.
3. If top-tier observations disagree:
   - **Operational/temporary facts** (elevator status, obstructions, automatic door working): the most recent observation wins; note `SUPERSEDED_BY_NEWER_REPORT`.
   - **Structural facts** (steps, handrails, door type, ramp presence): the fact is `conflicting`.
4. A `dispute` verification counts as a disagreeing assertion at the disputer's tier. An `outdated` verification at the same or higher tier marks the observation stale.

**Measurements** are compared with intervals (for "at least" thresholds such as width; reversed for "at most" thresholds such as slope):

- Interval = `value ± uncertainty`. If the uncertainty is missing, the method default applies: tape or laser ±1 cm, digital level ±0.5 percentage points, phone inclinometer app ±1.0 percentage point. These defaults are **provisional assumptions** to validate in Phase 07.
- Width ≥ `W`: satisfied if lower bound ≥ `W`; not satisfied if upper bound < `W`; otherwise `unknown` with `MEASUREMENT_BORDERLINE`.
- Several measurements: use the highest tier that has a decisive result. If decisive results at that tier disagree, the result is `conflicting`. Borderline results are ignored when a decisive result exists.

### 6.5 Freshness

| Temporal class | Examples | Freshness window (v1) | After the window |
|---|---|---|---|
| `structural` | steps, ramps, door width, handrails, restroom presence | 24 months | Excluded; requirement → `unknown` (`EVIDENCE_STALE`); UI prompts "confirm this is still true" |
| `operational` | elevator in service, automatic door working | 30 days | Excluded |
| `temporary` | obstruction, blocked entrance | `valid_until`, default observed + 7 days | Excluded; obstruction auto-expires |
| `route_check` | "route clear" confirmation | 7 days | Excluded |

The engine never reads the system clock: `asOf` is an input, which keeps results reproducible and testable.

## 7. Evaluation

### 7.1 Inputs and outputs

`evaluate(placeFacts, profile, asOf, { catalogVersion, engineVersion }) → SuitabilityResult` is a pure function in `accesslens-backend/packages/engine` (TypeScript), used by the API. A later Swift or Kotlin port must pass the same fixtures ([§12](#12-fixtures-and-expected-results)).

### 7.2 Scopes and aggregation

- **Entrance scope:** evaluate R01–R05 and R13 for each entrance. Choose the **best entrance** by the lexicographic minimum of (critical `not_satisfied`, critical `conflicting`, critical `unknown`, important `not_satisfied`, important `unknown`+`conflicting`, preferred `not_satisfied`). Ties go to the primary entrance, then by name. All entrance requirements must be met **by the same entrance**. The result names the entrance ("Use the side entrance (east)") and lists what fails at the others.
- **Route scope (MVP):** checkpoints with `on_main_route = true`. Worst case wins: any `not_satisfied` → `not_satisfied`; else any `conflicting` → `conflicting`; else any checkpoint lacking evidence → `unknown` (`PARTIAL_ROUTE_COVERAGE`); else `satisfied`. With no route checkpoints, the result is `unknown` (`NO_ROUTE_DATA`).
- **Route scope (P1 linear chain, Phase 05):** for a chosen entrance → destination, find the path through `checkpoint_connections` (breadth-first search on a small graph). Evaluate only checkpoints and connections on that path. A connection with no evidence makes the chain `unknown` for route requirements. **A tour link between two photos is never evidence of traversability** ([09 §6.4](09-spatial-experience.md#64-tour-links-are-not-traversability-evidence)).
- **Route scope (Phase 08 graph):** evaluate alternative paths and pick the best path under the same lexicographic rule.
- **Facility scope:** satisfied if any facility satisfies; not satisfied only from an explicit human negative (for example `place.accessible_restroom_absent`) or when every known facility fails a measured requirement; otherwise `unknown`.

### 7.3 Reason codes

| Group | Codes |
|---|---|
| Satisfied | `STEP_FREE_ROUTE`, `STEPS_WITHIN_LIMIT`, `HANDRAIL_OK`, `MEASURED_WITHIN_LIMIT`, `DOOR_OPERATION_ACCEPTED`, `ELEVATOR_IN_SERVICE`, `FACILITY_CONFIRMED`, `ROUTE_RECENTLY_CHECKED`, `SURFACE_CONFIRMED` |
| Not satisfied | `STEPS_EXCEED_LIMIT`, `HANDRAIL_MISSING`, `HANDRAIL_ONE_SIDE_ONLY`, `RAMP_TOO_STEEP`, `WIDTH_BELOW_MINIMUM`, `DOOR_OPERATION_NOT_ACCEPTED`, `ELEVATOR_OUT_OF_SERVICE`, `ELEVATOR_ABSENT`, `FACILITY_CONFIRMED_ABSENT`, `OBSTRUCTION_REPORTED`, `SURFACE_ISSUE_REPORTED` |
| Unknown | `NO_EVIDENCE`, `NO_MEASUREMENT`, `MEASUREMENT_BORDERLINE`, `METHOD_NOT_ACCEPTED`, `EVIDENCE_STALE`, `PARTIAL_ROUTE_COVERAGE`, `NO_ROUTE_DATA`, `DEPENDS_ON_UNKNOWN`, `NO_RECENT_CHECK`, `PARAMETER_MISSING` |
| Conflicting | `CONFLICTING_EVIDENCE`, `CONFLICTING_MEASUREMENTS` |
| Not applicable | `NO_STEPS_ON_ROUTE`, `NO_RAMP_ON_ROUTE`, `SINGLE_LEVEL`, `NO_DOOR`, `DEPENDS_ON_ABSENT_FACILITY`, `NO_INDOOR_ROUTE` |
| Notes (any state) | `LOWER_TIER_DISAGREEMENT`, `SUPERSEDED_BY_NEWER_REPORT`, `DESIGNATED_NOT_MEASURED`, `VENUE_DECLARED_ONLY` |

### 7.4 Overall status precedence

```text
if place has no eligible evidence at all          → NO_DATA
if profile has no critical requirement set        → NO_MUST_HAVES_SET   (preference results still listed)
C = critical requirements whose result is not not_applicable
if any r in C is not_satisfied                     → BARRIER
if any r in C is unknown or conflicting            → CANNOT_CONFIRM
if any important requirement is not_satisfied      → MEETS_MUST_HAVES_WITH_GAPS
otherwise                                          → MEETS_MUST_HAVES
```

If every critical requirement is `not_applicable` (for example the only must-have is an elevator and the venue has one level), the critical check passes and evaluation continues with important requirements.

| Status | EN label | TR label | Icon (SF Symbol, proposed) | Map pin |
|---|---|---|---|---|
| `MEETS_MUST_HAVES` | Meets your must-haves | Olmazsa olmazlarınızı karşılıyor | `checkmark.circle.fill` | solid, green |
| `MEETS_MUST_HAVES_WITH_GAPS` | Meets must-haves · some gaps | Olmazsa olmazlar karşılanıyor · eksikler var | `checkmark.circle` + badge | solid, green with amber dot |
| `CANNOT_CONFIRM` | Can't confirm your must-haves | Olmazsa olmazlarınız doğrulanamıyor | `questionmark.circle.fill` | solid, slate |
| `BARRIER` | Barrier for your must-haves | Olmazsa olmazlarınız için engel var | `exclamationmark.triangle.fill` | solid, red |
| `NO_MUST_HAVES_SET` | Set your must-haves for a personal result | Kişisel sonuç için olmazsa olmazlarınızı seçin | `slider.horizontal.3` | neutral |
| `NO_DATA` | No accessibility info yet | Henüz erişilebilirlik bilgisi yok | `circle.dashed` | dashed outline |

Every status always has an icon and text, never colour alone ([04 UX §6](04-ux-and-design-system.md#6-status-language-colour-and-iconography)). The word "accessible" is never used as a blanket verdict.

### 7.5 Pseudocode

```ts
function evaluate(place: PlaceFacts, profile: Profile, asOf: Date, v: Versions): SuitabilityResult {
  const facts = resolveFacts(place, asOf);            // §6: eligibility, tiers, conflicts, freshness
  const entranceEvals = place.entrances.map(e =>
    ENTRANCE_REQS.map(id => evalRequirement(id, facts.at(e), profile)));
  const best = pickBestEntrance(entranceEvals, profile); // §7.2 lexicographic rule
  const results = [
    ...best.results,
    ...ROUTE_REQS.map(id => evalRoute(id, facts.route(place), profile)),
    ...FACILITY_REQS.map(id => evalFacility(id, facts.facilities(place), profile)),
    ...PLACE_REQS.map(id => evalPlace(id, facts.place(place), profile)),
  ].filter(r => profile.settings[r.requirementId] !== 'off');
  const status = overallStatus(results, profile, facts.hasAnyEligibleEvidence);
  return { status, results, chosenEntranceId: best.entranceId,
           otherEntrances: summarizeOthers(entranceEvals, best),
           coverage: coverage(results), asOf, ...v };
}
```

## 8. Coverage and the optional preference match

Weights: critical = 3, important = 2, preferred = 1. Let **A** be the requirements that are not `off` and not `not_applicable`.

```text
coverage = Σ_{r∈A, state∈{satisfied, not_satisfied}} w_r  /  Σ_{r∈A} w_r
```

`unknown` and `conflicting` count as not covered. The UI shows coverage as a count first ("Evidence answers 9 of your 11 needs") with a small bar; the weighted percentage is secondary.

**Preference match** is an internal metric, hidden in the MVP UI, and is never presented as an accessibility score. It is defined only when status ∈ {`MEETS_MUST_HAVES`, `MEETS_MUST_HAVES_WITH_GAPS`} and at least two non-critical requirements are known:

```text
preferenceMatch = Σ_{r∈A_noncritical, satisfied} w_r  /  Σ_{r∈A_noncritical, satisfied ∪ not_satisfied} w_r
```

## 9. Output contract (summary)

```json
{
  "placeId": "0193…",
  "status": "CANNOT_CONFIRM",
  "engineVersion": "1.0.0",
  "catalogVersion": "2026.11-1",
  "asOf": "2026-11-27T12:00:00Z",
  "chosenEntrance": { "checkpointId": "…", "name": "Side entrance (east)" },
  "coverage": { "known": 9, "applicable": 11, "weighted": 0.81 },
  "results": [
    {
      "requirementId": "R03", "importance": "critical", "state": "unknown",
      "reason": "NO_MEASUREMENT", "checkpointId": "…",
      "facts": [{ "key": "ramp.present", "value": true, "tier": 3 }],
      "evidence": [{ "observationId": "…", "observedAt": "2026-11-20T09:12:00Z", "tier": 3 }],
      "message": { "key": "R03.NO_MEASUREMENT", "args": { "checkpoint": "Side entrance (east)" } }
    }
  ],
  "otherEntrances": [{ "checkpointId": "…", "name": "Main entrance (north)", "failing": ["R01"] }]
}
```

Messages are returned as keys and arguments; clients render localized text from string catalogs. The full schema is in [07 §4.4](07-api-and-ai-contracts.md#44-suitability).

## 10. Presentation rules

- Lead with the status and the **one most important reason**, then the full list grouped as Must-haves · Important · Nice to have.
- Every result line shows where it applies (checkpoint), the evidence tier ("confirmed by 2 people"), and the date ("checked 7 days ago").
- `unknown` lines offer a contribution action ("Measure this ramp", "Add restroom info"), which links evaluation gaps to AccessCapture.
- The general information tab shows facts without personal judgement, including features that are irrelevant to the current profile.
- Suggested copy patterns, EN / TR:
  - "Use the side entrance (east): step-free via a ramp." / "Yan girişi (doğu) kullanın: rampa ile basamaksız."
  - "Ramp slope not measured yet." / "Rampa eğimi henüz ölçülmedi."
  - "Restroom door 78 cm (±1) — narrower than your 80 cm." / "Tuvalet kapısı 78 cm (±1) — sizin 80 cm'nizden dar."

## 11. Versioning and change control

- `engineVersion` (semver) changes when logic changes; `catalogVersion` (`YYYY.MM-n`) changes when requirements, defaults or freshness windows change.
- Every result stores both versions. Cached results are invalidated when either changes.
- Every change requires updated fixtures and a note in [17 Decisions](17-decisions-and-open-questions.md). Older fixtures stay in the test suite, pinned to their versions, to show intentional differences.

## 12. Fixtures and expected results

Fixtures are **synthetic test data**, always flagged `dataset: "fixture"`, and never shown as real places. They live at `accesslens-backend/packages/engine/fixtures/` (proposed path, Phase 03).

### 12.1 Fixture place FX-01 "Fixture Hall" (`asOf = 2026-11-27T12:00:00Z`)

| Checkpoint | Eligible observations (tier) |
|---|---|
| E1 Main entrance (north), primary | stairs: 4 steps, handrail one side (2); entrance: step-free route = no (2); door: manual swing, clear width 85 ± 1 cm, tape (2) |
| E2 Side entrance (east) | ramp present (3); slope **not measured**; entrance: step-free route = yes via ramp (2); door: automatic sliding, 110 ± 1 cm, tape (2) |
| L1 Lobby elevator | elevator present, status operational, observed 2026-11-22 (2) |
| C1 Ground-floor corridor (main route) | passage 140 ± 1 cm, tape (2); surface firm/even (2) |
| S1 Lobby seating | seating present (2) |
| RR1 Ground-floor restroom | designated accessible (2); door 78 ± 1 cm, tape (2) |
| Place survey | 3 public levels (2) |

### 12.2 Expected results — same place, different people

| Case | Profile (template + edits) | Best entrance | Key results | Status |
|---|---|---|---|---|
| A | Manual wheelchair, `aidClearWidthCm = 80` | E2 | R01 ✓ (step-free); **R03 unknown (critical, `NO_MEASUREMENT`)**; R04 ✓; R05 ✓; R06 ✓; R07 ✓; R08 ✗ (78 ± 1 < 80); R09 ✓; R10 unknown; R12 ✓; R13 ✓ | **CANNOT_CONFIRM** |
| B | Same as A, but R03 changed to *important* and `aidClearWidthCm = 75` | E2 | critical all ✓; R03 unknown (important); R08 ✓ (77–79 ≥ 75) | **MEETS_MUST_HAVES** (unknowns listed: ramp slope, recent obstruction check) |
| C | Walker/rollator template (no width entered, so R04/R09 inactive) | E2 | R01 ✓; R05 ✓; R06 ✓; R11 ✓; R12 ✓; R10 unknown (important); R03 unknown (preferred) | **MEETS_MUST_HAVES** |
| D | Cane template, R02 changed to *critical* with `handrailSides = both` | E2 | E1 fails R02 (one side only), E2 has no steps (R02 n/a); R12 ✓; R11 ✓ | **MEETS_MUST_HAVES** — "Use the side entrance; the main entrance has a handrail on one side only" |
| E | Powered wheelchair, `aidClearWidthCm = 85`, R03 changed to *critical* with limit 5 % | E2 | E1 fails R01 (4 steps); E2: R03 unknown (critical, slope unmeasured), R04 ✓; R08 ✗ (78 < 85, important) | **CANNOT_CONFIRM** |

Coverage for case A: applicable = 11 (R01, R03, R04, R05, R06, R07, R08, R09, R10, R12, R13); known = 9 (everything except R03 and R10). Weighted = (4×3 + 4×2 + 1×1) / (5×3 + 5×2 + 1×1) = 21/26 ≈ 0.81.

### 12.3 Variants that test the edge rules

| Fixture | Change from FX-01 | Profile | Expected |
|---|---|---|---|
| FX-01-M | E2 ramp slope measured 6.5 ± 0.5 %, digital level (3) | Case E (limit 5 %) | R03 ✗ at E2 (lower bound 6.0 > 5); E1 fails R01 and its door (85 ± 1 vs 85) is borderline, so E2 is shown as least bad → **BARRIER**, message lists both entrances |
| FX-01-M | same | Case A | R03 ✓ (upper bound 7.0 ≤ 8.33) → critical all ✓, R08 ✗ → **MEETS_MUST_HAVES_WITH_GAPS** |
| FX-01-O | New report: elevator out of service, observed 2026-11-26 (2) | Case C (walker) | Newer operational report wins → R06 ✗ (`ELEVATOR_OUT_OF_SERVICE`, note `SUPERSEDED_BY_NEWER_REPORT`) → **BARRIER** |
| FX-01-C | Second restroom door measurement 84 ± 1 cm by another user (2) | Case A with R03 *important* and R08 *critical* (width 80) | 78 ± 1 fails, 84 ± 1 passes, same tier → R08 `conflicting` (`CONFLICTING_MEASUREMENTS`) → **CANNOT_CONFIRM** |
| FX-01-S | Elevator operational report dated 2026-09-01 only | Case C | 87 days > 30-day window → R06 unknown (`EVIDENCE_STALE`) → **CANNOT_CONFIRM** |
| FX-01-B | Restroom door 80 ± 1 cm | Case A with R03 important | Interval 79–81 straddles 80 → R08 unknown (`MEASUREMENT_BORDERLINE`) |
| FX-01-AI | Extra unconfirmed AI suggestion "ramp slope looks gentle" | any | Results identical to FX-01 (suggestions are ineligible) |
| FX-00 | Place with no eligible observations | any | **NO_DATA** |

### 12.4 Invariants (property-based tests)

1. Any critical `not_satisfied` ⇒ status `BARRIER`.
2. Status ∈ {`MEETS_MUST_HAVES`, `MEETS_MUST_HAVES_WITH_GAPS`} ⇒ every applicable critical requirement is `satisfied`.
3. Adding or removing observations with `review_state = suggested` never changes any result.
4. `evaluate` is deterministic: identical inputs produce deep-equal outputs.
5. `unknown` and `conflicting` never increase the coverage numerator; `not_applicable` never appears in the denominator.
6. Moving `asOf` past a freshness window can only move results toward `unknown`, never toward `satisfied`.
7. Results for an entrance never mix evidence from two different entrances.

## 13. Open questions (tracked in [17](17-decisions-and-open-questions.md#4-open-questions-and-validation-backlog))

- Validate template defaults and labels with people with lived experience (Q-USR-01).
- Decide whether imported OpenStreetMap accessibility tags should ever count as tier-1 evidence, and how to label them (Q-DATA-03).
- Calibrate measurement method uncertainties with a small field study (Phase 07).
- Decide whether route-scope requirements need distance or effort measures (stamina profiles) before route geometry exists.

## 14. Implementation notes — engine 1.0.0, catalog 2026.11-1 (Phase 03, 2026-11-27)

Implemented in `accesslens-backend/packages/engine` (pure TypeScript, no I/O). Every fixture in §12 passes ([phase-03 evidence](phases/phase-03-map-and-personalization.md#9-evidence-2026-11-27)). Where this spec left a choice open, the engine does the following; each point is covered by a fixture or property test.

| # | Topic | What the engine does | Why |
|---|---|---|---|
| E1 | Missing parameters (§3) | A requirement turned on whose required parameter is `null` is left out of `results` and coverage and listed in `inactiveRequirements` with `PARAMETER_MISSING` | §3 says such requirements become `off`; listing them lets the UI ask for the value ("Needs your width") |
| E2 | Elevator status (R06) | Satisfied only with a **fresh** (30-day) `operational` report; presence alone gives `NO_RECENT_CHECK` | Required by FX-01-S (stale report → unknown) |
| E3 | `step-free = no` with `maxSteps = 0` (R01) | `not_satisfied` (`STEPS_EXCEED_LIMIT`) even without a step count | No step-free route means at least one step |
| E4 | R03 scope | Entrance only: n/a when entry is via steps or step-free by level/lift/elevator; main-route ramps are **not yet** merged in | Keeps entrance results single-source (invariant 7); route ramps follow with the Phase 05 chain |
| E5 | Route checkpoints (R09, R12) | Main-route checkpoints of type `corridor`, `lobby`, `outdoor_path` (entrances and elevators are evaluated in their own scopes) | §6.3 maps passages to these types; FX-01 case A needs R09 ✓ |
| E6 | R10 scope | Obstructions and route checks on route checkpoints, the chosen entrance and place level | Other entrances are not on the route used |
| E7 | Facility "every known facility fails" (R08, R14) | `not_satisfied` only when **every** designated accessible restroom has a decisive fail; an unmeasured one keeps it `unknown` (+ `DESIGNATED_NOT_MEASURED`) | Conservative: unknown is never turned into a fail by omission |
| E8 | Designated restroom + "none here" survey | R07 `conflicting` | Two human statements disagree |
| E9 | `no_door` | Accepted as a profile door operation (R05) and as a fact value (R04/R13 → `NO_DOOR`); the 07 §5.2 `doorOperation` registry has no such value yet, so no observation produces it today | Matches the §3 profile example |
| E10 | `place.elevator_absent` | Read from `place_survey.elevatorAbsent = true` if present → `ELEVATOR_ABSENT`; the attribute is not in the 07 §5.2 registry yet | Makes the reason code reachable once the registry adds it (Q-ENG-02) |
| E11 | Disputes | A `dispute` counts against the observation's categorical facts; measurements of a disputed observation are still used | Measurement disputes need a measured counter-value (Phase 06) |
| E12 | `venue_declared` measurements without uncertainty | Method default ±1 cm / ±1.0 pp, note `VENUE_DECLARED_ONLY` | Provisional, like the other defaults (§6.4) |
| E13 | Unit conversion | `mm` → cm; slope `degrees` → percent via tan, interval converted at both ends | 06 allows these units |
| E14 | Lead reason | `results` are sorted critical → preferred, then not satisfied → conflicting → unknown → satisfied → n/a; the first non-satisfied line is the lead (`SuitabilitySummary.lead`) | §10 "one most important reason" |
| E15 | Invariant 6 (§12.4) | Tested for single-source evidence. With competing reports, an older disagreeing report ageing out can uncover a newer one and move a result to satisfied (e.g. old "no restroom" vs newer "designated restroom") — intended by §6.4/§6.5 | The literal invariant contradicts the newest-evidence rules |
| E16 | `NO_DATA` | No observation passes eligibility **including** freshness (§6.1 rule 4) | Literal reading of §7.4 |
