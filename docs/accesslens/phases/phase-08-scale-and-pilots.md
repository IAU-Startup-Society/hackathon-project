# Phase 08 — Scale and Institutional Pilots

> **Phase status:** NOT_STARTED · **Last updated:** 2026-11-27
> **Read first:** [12 Roadmap](../12-roadmap.md) → this file → [15 Business & impact](../15-business-and-impact.md) · [08 Engine](../08-accessibility-engine.md) · [16 Cost & operations](../16-cost-and-operations.md) · [10 Security & trust](../10-security-privacy-and-trust.md) · [STATUS](../STATUS.md).

---

## 1. Objective and user value

Run a controlled campus pilot with an institutional partner and people with lived experience, evaluate whole visits as chains with alternative paths, give the institution structured evidence and a way to track barrier removal, and establish the operations (support, moderation, cost control, data partnerships) needed to expand responsibly.

**User value:** students, staff and visitors with mobility needs can plan entire visits on campus with evidence-backed, current information; the institution can prioritise and document improvements; volunteers see verified outcomes.

## 2. Scope

**In scope:** pilot agreement and governance; ethics approval for research activities; co-design and evaluation rounds; graph-based AccessChain evaluation with alternative paths; organisations, members and place stewardship; an institution dashboard (coverage, open barriers, resolutions, data freshness); volunteer operations (training, capture days, quality review); data-sharing strategy (including how to contribute back to OpenStreetMap without violating licences); service levels, support and incident response; cost controls at pilot scale; an expansion decision.

**Out of scope:** expansion beyond the pilot before the evaluation report; any claim of regulatory compliance; automatic submission to government systems unless an agreement and integration really exist.

## 3. Dependencies, assumptions, entry criteria

- **Depends on:** Phase 06 exit (trust and legal foundations); Phase 07 reports for any spatial features included in the pilot.
- **Assumptions:** a university partner (for example its disability student unit and facilities office) agrees to a pilot; participants are recruited with informed consent and fair compensation; the team can staff support during the pilot.
- **Entry criteria:** signed pilot agreement or letter of intent; ethics committee approval where research data is collected from participants; pilot KPIs agreed with the partner ([15 §4](../15-business-and-impact.md#4-pilot-design)).

## 4. Deliverables and task checklist

| ID | Task | Priority | Owner role | Effort | Depends on | Parallel with |
|---|---|---|---|---|---|---|
| P08-T01 | Pilot agreement: scope, buildings, data ownership and licensing, permissions for capture, communication plan, exit terms | P0 | Founder + partner | External | Phase 06 | T02 |
| P08-T02 | Ethics application and participant materials (information sheet, consent, accessible formats, compensation, withdrawal) | P0 | Founder + academic partner | External | — | T01 |
| P08-T03 | Co-design round 2: validate catalog v1 labels, templates, status language, tour usefulness; update catalog to v2 with recorded rationale | P0 | Design + founder | 5 + sessions | T02 | T04 |
| P08-T04 | Graph AccessChain: path search over checkpoints and connections with the engine's lexicographic rule; alternative-path explanations; unknown edges stay unknown | P0 | Backend + iOS | 6–8 | — | T03 |
| P08-T05 | Organisations, members, place stewardship; role-based access for institution staff | P0 | Backend | 3–4 | — | T04 |
| P08-T06 | Institution dashboard (web): coverage per building and requirement, open barriers by category, freshness, resolution timeline, export | P1 | Web/backend | 8–12 | T05 | — |
| P08-T07 | Volunteer operations: capture-day playbook, training material, quality review sampling, recognition that rewards verified quality not volume | P0 | Founder + design | 4 | Phase 06 | T03 |
| P08-T08 | Data-sharing strategy: what can be shared, under which licence; OpenStreetMap contribution guidelines compliance; partner data agreements | P1 | Founder + counsel | External | T01 | — |
| P08-T09 | Operations: support channel, incident response, moderation staffing, service objectives, on-call for pilot hours | P0 | Founder + backend | 3 | Phase 06 | — |
| P08-T10 | Cost controls at pilot scale: budgets and alerts per environment; analysis caps; storage lifecycle rules | P0 | Backend | 2 | Phase 06 | — |
| P08-T11 | Pilot evaluation: KPIs, surveys (with consent), barrier outcomes, a written report with limitations; expansion go/no-go | P0 | Founder + partner | 5–10 | All | — |
| P08-T12 | Platform expansion assessment: Android/web client need, based on pilot participants' devices and requests | P2 | Founder | 2 | T11 | — |

## 5. Data, API and migration changes

- `organizations`, `organization_members`, `place_stewardships` ([06 §4.10](../06-data-model.md#410-later-tables-outline)).
- `GET /v1/places/{id}/chain` returns alternative paths and the chosen path with reasons.
- Institution endpoints under `/v1/orgs/{id}/*` (coverage, barriers, exports) with organisation-scoped authorization.
- Catalog v2 (if co-design changes it) with migration notes and fixtures.

## 6. Implementation notes and expected behaviour

- The institution sees evidence and status; it cannot edit community observations or change verification tiers except through the same verification rules as everyone else (stewardship is not authority over truth).
- Reports marked "resolved" by the institution still need after-evidence and independent verification.
- Dashboards show unknown and stale coverage prominently, so gaps are not mistaken for accessibility.

## 7. Tests and acceptance

- Graph evaluation fixtures with alternative paths, missing edges and conflicting evidence.
- Organisation-scoped authorization tests.
- Accessibility audit of the dashboard (WCAG 2.2 AA target).
- Pilot KPIs measured as agreed; survey instruments reviewed for accessibility.

## 8. Definition of done and exit gate

Done when the pilot ran for its agreed period, the evaluation report is published to the partner, outcomes and limitations are documented in STATUS.md and [15](../15-business-and-impact.md), and the founder has recorded an expansion decision.

## 9. Risks

| Risk | Mitigation |
|---|---|
| Partner priorities change | Written agreement with scope and exit terms; value delivered early (barrier reports) |
| Low participation | Co-design from the start; compensation; accessible sessions; useful features before asking for data |
| Data seen as an official audit | Clear labelling: community evidence, not an inspection; no compliance claims |
| Operating costs exceed budget | Caps and alerts; storage lifecycle; pilot-limited scope |

## 10. Carry forward

Evidence for business hypotheses ([15](../15-business-and-impact.md)), catalog improvements, and the case for (or against) expansion to more campuses or municipalities.
