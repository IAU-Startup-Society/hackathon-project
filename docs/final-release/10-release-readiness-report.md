# 10 — Release readiness report (hackathon demo, 2026-11-28)

**Verdict: backend ready for the demo; iOS app pending one full test run plus the iPhone run; T Blok routing pending the field survey. Not production-ready** (no device verification, no production deployment).

| Area | Implemented | Integrated | Automated tests | Simulator | iPhone |
|---|---|---|---|---|---|
| Backend API (places, capture, facts, tours, indoor, live) | ✅ | ✅ | ✅ 264 + 56 + 13 pass | — | via tunnel ⏳ |
| Shared server :3310 | ✅ current build | ✅ | ✅ live smoke | — | ⏳ |
| AccessMap / Place detail | ✅ | ✅ | other sessions | other sessions | ⏳ |
| AccessView (photo walkthrough, 360° viewer) | ✅ | ✅ | other sessions | other sessions | ⏳ |
| AccessPath (routing, preview, manual navigation, reports) | ✅ | ✅ | ✅ engine + integration | other sessions | ⏳ |
| AccessCapture | ✅ checkpoints, connections, observations | ⚠️ publish via CLI; measurements via API | other sessions | other sessions | ⏳ |
| Live Lens + Path First | ✅ | ✅ | other sessions (128 + 41) | other sessions | ⏳ |
| Consumer redesign | ✅ | ✅ committed | owner: 195 unit pass; UI audits 4 pass / 4 contrast fails | owner | ⏳ |
| T Blok real data | partial | ✅ published v1 | — | — | survey ⏳ |
| Demo fixture | ✅ labelled | ✅ | ✅ | ✅ | ⏳ |

Definition-of-done gaps: whole iOS suite after the redesign commit; iPhone run; T Blok survey.
