# 14 — Pitch and Demo

> **Status:** proposed script (not rehearsed) · **Last updated:** 2026-11-27 · Event format and language unconfirmed ([13 §1](13-hackathon-execution.md#1-assumptions-to-confirm-at-the-start)).

## 1. Narrative (2–3 minutes)

| Time | Beat | Say (draft) | Show |
|---|---|---|---|
| 0:00–0:20 | The problem, in one doorway | "This entrance has a 'wheelchair accessible' label. For Elif, who uses a wheelchair, it works only through a side door whose ramp nobody has measured. For Murat, who uses a cane, the main stairs are fine — if there's a handrail. Same entrance, different answers." | Photo of the real campus entrance |
| 0:20–0:35 | Why it matters | "One in six people worldwide experience significant disability, according to WHO. In a 2025 survey of over 4,000 disabled people in the UK, almost half said it's hard to get access information before leaving home." | Two cited numbers on screen with sources |
| 0:35–1:25 | Live: Lens | Open Lens, Analyze the entrance; "the AI only reports what it can see — steps, a handrail, a door — never widths or 'compliance'. It stays a suggestion until I confirm it." Marker anchors on the stairs (or "placed by tap"). Confirm, publish to the place. | Live AR on the iPhone |
| 1:25–2:00 | Live: map and personal results | "Back on the map, the place now shows today's evidence, who confirmed it and when." Switch wheelchair → cane → walker: statuses and reasons change. Point at "Can't confirm: ramp slope not measured". | Explore, place detail, profile switch |
| 2:00–2:25 | Live: inside, remotely | Open the photo walkthrough, move to the corridor, tap the elevator hotspot — the same evidence record. | AccessView |
| 2:25–2:50 | Impact and next step | "This supports SDG 11.7 and 10.2 and the CRPD's call to identify barriers. Next: a campus pilot with the university's disability unit, co-designed with students who use mobility aids." | Slide: SDGs, pilot plan |
| 2:50–3:00 | Close | "AccessLens — see the world differently." | Logo |

Adjust to the event: if the stage is far from the real entrance, run the Lens step on a permitted physical feature near the stage, or play the labelled recording of the real run ([§4](#4-backup-demo)).

## 2. Live demo sequence (operator checklist)

1. Demo build open on Explore; profile "Elif (wheelchair)" active; contributor signed in; network checked.
2. Lens → Analyze → wait for suggestions → place/confirm → Save to place → checkpoint → step-free answer → Publish.
3. "View on map" → place detail → reasons → switch profiles (wheelchair → cane → walker).
4. Explore inside → node 2 → hotspot.
5. (P1) Create improvement report → share preview.
6. (P1) Impact counts (genuine, deduplicated, with definitions).

## 3. Visual and spoken honesty rules

- Say "suggestion" and "confirmed", never "the AI verified".
- If the marker was placed by tap, say so ("ARKit couldn't find the surface, so I place it").
- Label fixtures, recordings and replays on screen and out loud.
- Quote only numbers from [STATUS.md](STATUS.md) for performance (latency, placement); otherwise say "we haven't measured that yet".

## 4. Backup demo

| Failure | Backup | Label |
|---|---|---|
| Network | Phone hotspot → else replay of a real analysis captured earlier that day via the fixture provider | "Recorded result · <time>" |
| AR | Tap-to-place or photo mode | "Placed by tap" / "Photo mode" |
| Tour images | Text tour | — |
| Everything | Screen recording of the real run from earlier that day | "Recorded run, <date, time>" |

## 5. Judges' likely questions

| Question | Answer (truthful) |
|---|---|
| How accurate is the AI? | "We measured X on N frames today" if done; otherwise "not evaluated yet — that's why nothing counts until a person confirms it, and why the AI can't output measurements." Research shows multimodal models are poor at measuring widths and slopes [AI-40]. |
| Isn't this like Google Maps' accessibility labels? | Those are binary and entrance-focused; we show evidence, dates, unknowns and results for each person's needs. |
| Who else does this? | Ginto grades places per profile; research like RASSAR does live AR detection; Wheelmap crowdsources. We haven't found a product combining on-site AR capture, personal results and indoor walkthroughs on one evidence model. |
| Privacy? | Needs profiles stay on the phone; one photo per tap, after consent naming the AI provider; no people in captures; short retention; legal review before any pilot. |
| Business model? | [15 §2](15-business-and-impact.md#2-business-hypotheses): free for people; institutions (universities, municipalities, venues) pay for audit workflows, dashboards and verified tours — hypotheses to test in a pilot. |
| Safety? | Information aid, not navigation; never says "clear" or "safe". |
| Why AR? | It turns on-site observation into structured, located evidence quickly; the main value for people planning visits is the map, the personal result and the tour. |
| Is your name taken? | There's a CHI 2024 research system called AccessLens; we'd run trademark checks and likely rename before launch. |

## 6. Claims checklist

Before the pitch, a teammate who didn't write it checks every claim:

- [ ] No "first", "only", "certified", "compliant", "verified by AI", "safe route".
- [ ] 1.3 billion described as disability broadly, never as wheelchair users or our market.
- [ ] No claim of moving SDG indicators, UN endorsement, campus partnership or co-design unless real and documented.
- [ ] Every performance number appears in STATUS.md with how it was measured.
- [ ] Fixture and recorded content labelled.
- [ ] Turkish statistics quoted with their year (TÜİK 2011: 3.3 % have a lot of difficulty walking or using stairs; 2025 survey definitions differ).
- [ ] Turkish legal context stated carefully: the legal deadline for existing public buildings was 2013; official accessibility certification belongs to provincial commissions.
