# 10 — Known limitations and next steps

## 1. Limitations (say these in the demo)

| # | Limitation | Consequence | Mitigation |
|---|---|---|---|
| L1 | **Nothing verified on the iPhone** | Alignment of the floor line, stability, latency and thermal behaviour are unknown | Device checklist 09 §3 (first task) |
| L2 | No ramp, curb, threshold, cable or handrail class on device (model has none) | Ramps only from opt-in cloud hints, unlocated or with a coarse side; ramp recall **unmeasured** | Collect ramp frames; P2 custom model |
| L3 | Semantic model: touching objects of a class are one region | Two chairs can be one footprint; "may be several objects" is only a hedge | Footprint (not identity) is what the passage uses |
| L4 | Single floor plane per level; a ramp the model labels as floor is projected as flat | Distances on slopes are approximate; slope is never estimated | Stairs end the passage; slope unknown is stated |
| L5 | Disc footprint (no length, no turning space) | Tight turns may look passable for a long wheelchair (**false-clear risk**) | Width only "camera estimate"; P1 swept-volume checks |
| L6 | Floor width = observed floor; walls/edges not segmented as floor shrink it; FOV limits it near the camera | Passages may look narrower or start later than reality (false-blocked) | Prefer false-blocked over false-clear |
| L7 | Glass: floor seen through frameless glass can be connected floor | A passage could extend toward a glass wall the model labels as floor/window | Doorways stop passages; glass walls remain a known risk |
| L8 | Under tables/through chair legs: floor visible under furniture | The contact line is the first non-floor cell above floor, so floor *beyond* legs may look connected around them | Inflation by half width + margin; unconfirmed on device |
| L9 | Ground grid built on the main actor | May cost camera FPS on A15 | Measure; move to engine queue if needed |
| L10 | Cloud prompt v2 evaluated on 6 frames, one run each; missed a cable once that v1 reported | Possible recall trade-off | Repeat runs on more frames before relying on it |
| L11 | Elevator often reported as "door" by Gemini (R-13, Live 2.0) | Elevator not named | Observe on device |
| L12 | Tab bar still visible in Lens | Less immersive | Needs app-target change (UI-redesign session) |
| L13 | Image-only band covers the whole connected floor width | Only shown as text (no drawing), so no visual impact | — |

## 2. Risk register additions (path first)

| ID | Risk | L / I | Mitigation / status |
|---|---|---|---|
| PF-R1 | Users read the lime line as "go" | M / H | Dashed, no arrows, "Observed candidate — not a verified route" on every card; lime is never "verified" |
| PF-R2 | False clear through an unobserved gap | L / H | Unknown never traversed; start window; 2-vote clearing; tests |
| PF-R3 | False blocked in cluttered rooms | M / M | Acceptable direction of error; card tells the person to scan for another way |
| PF-R4 | Stale passage after a person/object enters | M / H | Blockage replaces the shown passage immediately; floor evidence TTL 6 s |
| PF-R5 | Prompt v2 changes cloud recall | M / M | v1 kept; comparison script; more frames needed |

## 3. Next steps (in order)

1. Phone run (09 §3), fix the first real failure.
2. Ramp frames + prompt evaluation.
3. Performance: off-main ground grid if needed; then decide on Depth Anything V2 Small (PF-02) with an on-phone benchmark.
