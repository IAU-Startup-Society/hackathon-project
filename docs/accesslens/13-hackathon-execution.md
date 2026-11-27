# 13 — Hackathon Execution Plan

> **Status:** proposed (planning; nothing executed) · **Last updated:** 2026-11-27
> **Owns:** day-of assumptions, team tracks, P0/P1/P2 scope and cut order, time-boxed schedules (4, 6 and 8 hours), integration checkpoints, the demo-readiness checklist and the fallback matrix.
> **Related:** [12 Roadmap](12-roadmap.md) (phase order and gates) · phase files [01](phases/phase-01-foundation.md)–[05](phases/phase-05-hackathon-integration.md) · [14 Pitch & demo](14-pitch-and-demo.md).

---

## 1. Assumptions to confirm at the start

Nothing below is confirmed yet. Spend the first 15–20 minutes settling these; each has an owner role and a fallback.

| # | Question | Known so far | If the answer is bad |
|---|---|---|---|
| A1 | How much time is left until judging? | Unknown | Pick the 4-, 6- or 8-hour plan ([§4](#4-time-boxed-schedules)) |
| A2 | Team size and skills (iOS/ARKit, TypeScript, design/pitch)? | Unknown | Use the matching team configuration ([§2](#2-team-configurations)) |
| A3 | Which iPhones, which iOS versions, any LiDAR (Pro) model? | One iPhone 13 (non-LiDAR) is paired with the dev Mac; its iOS version is unknown | Tier B plan: raycast + tap-to-place |
| A4 | Does Xcode 26.4 install and debug a blank app on that iPhone? | Not tested. Xcode 27 needs macOS 26.6+, the Mac has 26.5.1 | See [ADR-009](17-decisions-and-open-questions.md#adr-009--ios-deployment-target-toolchain-and-devices): update path or alternative Mac/device |
| A5 | Apple ID signing set up for on-device runs? | Unknown | A free personal team is enough for local device runs |
| A6 | AI provider API key with billing (paid tier) and a spend cap? | Unknown | Fixture provider + manual entry, labelled ([§7](#7-fallback-matrix)) |
| A7 | Hosting account (container + PostGIS) or tunnel only? | `cloudflared` and `ngrok` installed; Docker installed but its daemon was not running | Laptop + Compose + HTTPS tunnel |
| A8 | Written permission to capture at a campus entrance and inside one building? | Unknown | Public outdoor entrance only; tour of a space the team controls; never capture without permission |
| A9 | Is a 360° camera available? | Unknown | Photo walkthrough only (P0 design) |
| A10 | Tape measure and a level (or a level app) available? | Unknown | Skip measurements; unknown slope stays unknown |
| A11 | Event rules: is pre-written planning allowed (yes for docs, presumably), and pre-written code? | Unknown | Follow the rules; this plan assumes code starts at the event |
| A12 | Pitch length, language, format; live demo on stage or recorded? Is there a real physical feature (steps, door, ramp) near the stage? | Unknown | Adapt [14](14-pitch-and-demo.md); use a recorded real run, labelled, if a live target is impossible |

Record the answers in [STATUS.md](STATUS.md) under "Kickoff facts".

## 2. Team configurations

| Team | Tracks | Plan |
|---|---|---|
| 1 person | All, sequentially | 8 hours minimum for P0-lite ([§4.3](#43-4-hour-plan-p0-lite)); no P1 |
| 2 people | iOS (A+B) · backend + data + pitch (C+D) | P0 in 6–8 hours |
| 3 people | iOS spatial (A) · iOS product (B) · backend (C); D shared | P0 + one or two P1 in 8 hours |
| 4–5 people | A · B · C · D | P0 + several P1 in 8 hours |

Track definitions are in [12 §2](12-roadmap.md#2-dependencies-and-critical-path).

## 3. Scope: P0, P1, P2 and cut order

**P0 (the demo cannot happen without these):**

1. iOS app on a real iPhone talking to the API over HTTPS (Phase 01).
2. Lens: live AR, Analyze, suggestions in the findings tray, ≥ 1 marker anchored automatically or by tap, confirm/reject, consent and safety copy (Phase 02).
3. Save confirmed findings to a seeded real place and checkpoint and publish them with a contributor account (Phase 02).
4. Explore map/list with status pins; place detail with evidence, dates and tiers (Phase 03).
5. Engine with fixtures, three or more profiles, switching changes the result with reasons (Phase 03).
6. A real three-stop photo walkthrough with hotspots linked to published observations, plus the text tour (Phase 04).
7. Labels for suggestions, unknowns and any fixture or recorded data (all phases).

**P1 (stretch, in this order of value):** 360° viewer (if spherical images exist) · improvement report + share · linear chain view · manual measurements in the capture flow · impact counts · structured reviews · on-device face blur · filters · in-app place creation.

**P2 (after the event, Phases 06–08):** accounts with Sign in with Apple, moderation, verification UX, staleness flows, async jobs, automatic periodic analysis, on-device models, AR measurement, persistent anchors, RoomPlan/3D, institution dashboards.

**Cut order when time runs short** (cut from the top): reviews → impact counts → filters → chain view → 360° viewer → report export → measurements UI → in-app place creation → automatic anchoring (keep tap-to-place) → photo walkthrough hotspots beyond one per stop.

**Never cut:** consent and safety copy, the "suggestion" label, unknown/conflict states, fixture and recorded-result labels, the text alternative for the tour, the findings list in Lens.

## 4. Time-boxed schedules

Times are offsets from kickoff. ◆ marks a gate that must pass before moving on.

### 4.1 8-hour plan (3–4 people)

| Time | Track A — iOS spatial | Track B — iOS product | Track C — backend/AI | Track D — data/pitch |
|---|---|---|---|---|
| 0:00–0:20 | Confirm A3–A5: blank app on the iPhone | Confirm A12 | Confirm A6–A7 | Confirm A8–A10; send permission requests |
| 0:20–1:15 | iOS project, package, tabs (with B) | DesignSystem tokens, APIClient generation | Repo, Compose (PostGIS :5433), NestJS skeleton, migrations, seed (pilot place + checkpoints + fixture place), contracts export, guest auth, tunnel or deploy | Walk the pilot venue: name checkpoints, take walkthrough photos, measure doors/ramps |
| ◆ 1:15 | **Gate 01:** the iPhone lists the seeded place over HTTPS | | | |
| 1:15–3:30 | ARView session, coaching, keyframe capture, upload, findings tray | Explore map/list, place detail (facts, evidence, provenance) | Analysis endpoint, provider adapter, validation, suggestions; observation lifecycle; publish; invite codes | Tour manifest draft; EN/TR copy for statuses and templates; pitch outline |
| 3:30–4:30 | Anchoring (keyframe raycast) + tap-to-place; confirm/reject; save to place | Profile templates, editor, switching; status pins | Engine package + fixtures; suitability endpoint | Capture the hotspot observations through the app (real, published) |
| ◆ 4:30–5:00 | **Integration 1:** run the P0 flow on the device end-to-end; list blockers | | | |
| 5:00–6:15 | Photo mode; consent and safety screens; marker labels; P1 face blur if ahead | Tour viewer (photo walkthrough), text tour; "View on map" from publish | Tour API + manifest loader; deploy; budget cap; P1 report endpoint | Load tour; pitch deck; P1 report copy |
| ◆ 6:15–6:45 | **Integration 2 and feature freeze** | | | |
| 6:45–7:30 | VoiceOver and Dynamic Type pass; fixes | Same | Security smoke checks ([§6](#6-demo-readiness-checklist)); logs clean | Record a real backup run (labelled); rehearse |
| 7:30–8:00 | Two full rehearsals; buffer | | | |

### 4.2 6-hour plan (3–4 people)

Same order with tighter boxes: Gate 01 at 1:00; parallel build 1:00–3:45; Integration 1 at 3:45–4:15; finish P0 and at most one P1 (report share **or** chain view) by 5:00; freeze at 5:00; accessibility pass, backup recording and two rehearsals by 6:00. The tour may use captions and hotspots on two stops if time is short, but keeps the text tour.

### 4.3 4-hour plan (P0-lite)

| Time | Work |
|---|---|
| 0:00–0:45 | Assumptions; skeleton: API + seed (pilot place, checkpoints with real names) + iOS shell listing places over a tunnel |
| 0:45–2:15 | Lens: Analyze → findings tray → tap-to-place (automatic placement only if it works in the first attempt) → confirm → publish to the seeded checkpoint. In parallel: place detail + engine with three fixed templates (editor limited to must-have toggles) |
| 2:15–3:00 | Photo walkthrough (3 stops, one hotspot each, text tour); status pins on the map |
| 3:00–3:30 | Integration run; fix the worst issue only |
| 3:30–4:00 | Backup recording (labelled); rehearsal |

Cut in P0-lite: in-app place creation, measurements UI, reviews, reports, impact, 360°, filters, deployment (tunnel instead).

## 5. Integration checkpoints

At each checkpoint, one person runs the full scenario in [11 §4](11-testing-and-evaluation.md#4-end-to-end-scenario-capture-to-discovery) on the demo iPhone while others watch; blockers are fixed in priority order (P0 path first). The checkpoint result is written to STATUS.md: which steps passed, which failed, and the measured analysis latency of that run.

## 6. Demo-readiness checklist

**Device and build**
- [ ] Demo build (Demo configuration, deployed or tunnel URL badge visible in Me)
- [ ] Charged above 80 %, Low Power Mode off, Do Not Disturb on, auto-lock off
- [ ] Screen mirroring or capture to the projector tested at the venue
- [ ] Contributor account signed in; three profiles prepared (wheelchair, walker, cane) and switchable

**Data**
- [ ] Pilot place, checkpoints and observations are real, permitted and published; no fixture data visible unless labelled
- [ ] Walkthrough images checked for people and sensitive content
- [ ] Evidence dates and tiers display correctly

**Network and services**
- [ ] `/v1/ready` green; AI budget cap set; provider key valid
- [ ] Phone hotspot available as a backup network
- [ ] Logs show no profile bodies, tokens or image bytes

**Security smoke checks**
- [ ] No provider key in the app bundle (search the built app for key prefixes)
- [ ] Guest cannot publish; another user's scan returns 404
- [ ] Public evidence images have no EXIF/GPS metadata

**Accessibility and honesty**
- [ ] Manual checklist in [11 §8](11-testing-and-evaluation.md#8-manual-accessibility-checklist-run-before-the-demo) done
- [ ] Claims checklist in [14 §6](14-pitch-and-demo.md#6-claims-checklist) reviewed by someone who did not write the pitch
- [ ] Backup recording labelled with date, time and "recorded run"

## 7. Fallback matrix

| Failure on stage | Fallback | How it is labelled |
|---|---|---|
| Network down | Phone hotspot; else replay a **real** analysis captured earlier today through the fixture provider | Badge "Recorded result · 27 Nov 14:32" on every replayed finding |
| AI provider error or budget reached | Manual entry of the feature in the findings tray | "Added manually" |
| AR tracking poor or no plane | Tap-to-place; or photo mode on the same scene | "Placed by tap" / "Photo mode" |
| App crash | Relaunch (state is on the server); second device if available | — |
| Tour images fail to load | Text tour | — |
| Everything fails | Screen recording of a real earlier run | "Recorded run, 27 Nov, <time>" spoken and on screen |

A replay or recording is never presented as live.

## 8. Working agreements for the day

- One repository and one branch strategy decided at kickoff (the founder's call; this repository is not yet under version control). Small, frequent commits by path; nobody rewrites shared history.
- Contract changes after the Phase 01 freeze are additive only and announced to the team before merging.
- Secrets live in `.env` files that are never committed; `.env.example` lists names only.
- Every result shown in the demo must come from the real system or be visibly labelled.
- STATUS.md is updated at each gate: what was done, what was verified on the device, what is still unverified.
