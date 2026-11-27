# 15 — Business, Pilot and Impact

> **Status:** hypotheses (nothing validated) · **Last updated:** 2026-11-27
> **Owns:** stakeholders, business hypotheses, participatory design and validation, pilot design, impact measurement.

## 1. Stakeholders and value

| Stakeholder | Value | What they give |
|---|---|---|
| People with mobility needs and carers | Plan whole visits with personal, evidence-backed results | Needs (on device), reviews, contributions |
| Volunteers and students | Meaningful, visible contribution | Captures, confirmations |
| University disability unit / facilities | Structured, dated evidence of barriers; progress tracking; material that may support their own accessibility work (e.g. YÖK orange-flag applications need 10–30 photos per campus [MKT-63]) | Permission, priorities, fixes |
| Municipalities, venues | Evidence to prioritise improvements; credible information for visitors | Data partnerships, funding |

## 2. Business hypotheses

| # | Hypothesis | How to test (pilot) |
|---|---|---|
| H1 | The consumer app stays free; institutions pay | Letters of intent; pilot agreement with budget |
| H2 | Universities will pay for a campus accessibility evidence workflow (capture days, dashboards, reports) | Willingness-to-pay interviews with disability units and facilities offices |
| H3 | Municipalities will fund mapping of public spaces with citizen participation | Talks with municipal accessibility units; grant programmes |
| H4 | Venues will pay for verified tours and evidence-backed listings — **but** venue payment must never buy verification | Governance: verification stays independent; paid features limited to tours and presentation |
| H5 | Grants (EU, national research and development agencies, development organisations) can fund the pilot | Grant calls matching inclusion/smart-city themes |
| H6 | Open data sharing increases trust and adoption | Decide licence (e.g. CC0/ODbL layer) after legal review |

Comparable models: venue-paid professional guides (AccessAble), business clients (Sociability), free app + paid studio (Ginto), donations and grants (Wheelmap) [MKT-17, MKT-24, MKT-38, MKT-04].

## 3. Participatory design and validation

Principles (W3C WAI; CRPD Art. 4(3) and General Comment 7) [SDG-31, SDG-03, SDG-05]: involve people with a **variety** of mobility needs (manual and powered wheelchair, walker/rollator, cane, crutches, limited stamina, carers); do not generalise from one or two people; **compensate** participants and cover transport; accessible sessions (step-free venue, accessible formats, breaks); work with representative organisations; publish what changed because of their input.

Validation plan:

| Round | When | Focus | Method |
|---|---|---|---|
| 0 | Hackathon | None claimed | — |
| 1 | Phase 06 | Status language, profile templates and labels, place detail comprehension, tour usefulness | 6–10 moderated sessions, think-aloud, consent |
| 2 | Phase 08 | Whole-visit planning on campus; trust in evidence tiers; contributor flow | Field study with consented participants; ethics approval |

## 4. Pilot design

- **Partner:** a Turkish university's disability student unit and facilities office (the unit must ensure campus accessibility under the YÖK regulation [SDG-33]).
- **Scope:** 5–10 buildings used by students with mobility needs; entrances, main routes, elevators, accessible restrooms; tours for 3–5 key buildings.
- **Governance:** pilot agreement (data ownership, licence, capture permissions, privacy, exit), ethics approval for research with participants, legal review items closed ([10 §10](10-security-privacy-and-trust.md#10-questions-for-legal-counsel)).
- **Duration:** one semester.
- **KPIs:** evidence coverage for the five most common must-haves per building; median evidence age; suggestion correction rate; barriers reported → acknowledged → resolved with evidence; participant-reported planning confidence and unexpected-barrier incidents (survey, consented).

## 5. Measuring impact honestly

| Type | Metric | Counted from | Never |
|---|---|---|---|
| Activity | Places assessed, observations published, corroborations, tours, reports | Deduplicated `impact_events` ([06 §4.9](06-data-model.md#49-reports-and-impact)) | Inflated by retries or re-publishing |
| Data quality | Coverage, freshness, conflict rate, correction rate | Engine and analysis tables | Shown without definitions |
| Outcome | Barriers resolved **with after-evidence and independent verification** | Report status events (Phase 06) | "Lives changed", "people helped", CO₂ savings |
| Experience | Planning confidence, unexpected barriers | Consented surveys (Phase 08) | Claimed without data |

Gamification, if ever added, rewards verified, corroborated contributions — not upload volume.
