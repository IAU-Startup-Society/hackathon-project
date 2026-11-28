# 05 — T Blok field survey (real data, İAÜ Florya Kampüsü)

> **For:** a teammate standing in T Blok with the iPhone. No backend knowledge needed for Part A; Part B is done at the Mac afterwards.
> **Data read from the dev database on 2026-11-28 03:35** (read-only queries; nothing was changed).
> **Rule:** record only what you saw or measured. If you are not sure, choose "Not sure" or leave it out. An empty answer is better than a guessed one — the app treats missing data as *unknown*, never as *accessible*.

## 1. What exists today

Place `53a2e98a-904e-8936-8ce6-27fb669542fa` · **İAÜ Florya Kampüsü — T Blok** · real (not a fixture) · 3 floors: Zemin kat (0), -1. kat, -2. kat.

| # | Checkpoint (as named in the app) | Type | Floor | Short id |
|---|---|---|---|---|
| C1 | T Blok zemin girişi | entrance | 0 | `01a21e46-c5fa` |
| C2 | -1. kata inen dış merdiven | stairs | 0 | `01a21e46-c5ff` |
| C3 | -1. kat girişi (B1) | entrance | -1 | `01a21e46-c602` |
| C4 | -1. kat asansör koridoru | corridor | -1 | `01a21e46-c606` |
| C5 | -1. kat asansörü | elevator | -1 | `01a21e46-c609` |
| C6 | İç merdiven (-1 → -2) | stairs | -1 | `01a21e46-c60c` |
| C7 | -2. kat koridoru | corridor | -2 | `01a21e46-c60f` |
| C8 | Sınıf 19 (-2. kat) | room | -2 | `a4f7c950-de7b` |

Five older checkpoints are **archived** (Lobi girişi, Ana cam giriş, Engelli asansörü (B1), -2'ye iniş merdiveni, -2 koridoru); ignore them.

**Recorded connections (2):** C2 ↔ C3 *stairs*, C6 ↔ C7 *stairs*. No lengths.
**Published map:** version 1 (2026-11-27 23:38) = 8 checkpoints, 2 connections, 4 checkpoints with no connection at all (C1, C4, C5, C8).
**Confirmed observations (9, contributor-confirmed):** C3 door automatic sliding · C3 entrance step-free **yes** · C3 ramp, left handrail present · C1 entrance step-free **no** · C2 stairs handrail left present / right absent · C5 elevator operational · C6 stairs handrails both sides · C7 floor firm and even · C8 door manual swing.
**Measurements: 0.** No door width, ramp slope, step count or threshold height exists anywhere.
**Tour:** one published *photo walkthrough* of 10 ordinary photos (C1 → C8, flat, not 360°). **No genuine 360° panorama.**

**Result today:** routing from C1 to classroom 19 returns **"not connected"** for every profile (checked against the live server on :3310). That is correct: the map is incomplete; it says nothing about whether the building is accessible.

## 2. What is missing (in walking order)

| # | Question to answer on site | Record as | Why it matters |
|---|---|---|---|
| Q1 | How do you get from outside to **C3 (B1 entrance)** without stairs? Is there an outdoor ramp or level path? Where does it start? | New checkpoint (e.g. "B1 dış rampa başı", type entrance/ramp, floor -1 or 0) + connection *ramp* or *walkway* to C3 | Only C3 is recorded as step-free; today it is reachable only by the outdoor stairs C2 |
| Q2 | C1 → C2: is the top of the outdoor stairs reached directly from the ground entrance? | Connection C1 ↔ C2 (*walkway*) | Links the ground entrance to everything else |
| Q3 | C3 → C4: B1 entrance to the elevator corridor | Connection *walkway* (or *door* if you pass a door) | |
| Q4 | C4 → C5: corridor to elevator | Connection *walkway* | |
| Q5 | C4 → C6: corridor to the inner stairs | Connection *walkway* | |
| Q6 | **Does the elevator C5 stop at -2?** Ride it. Where do you come out? | If yes: new checkpoint "-2. kat asansör çıkışı" (type elevator, floor -2) + connection *elevator* C5 ↔ it + *walkway* from it to C7. If no: write "elevator does not serve -2" in the note; do not add a link | This is the only possible step-free way to classroom 19 |
| Q7 | Does the elevator also serve floor 0? | Optional: checkpoint on floor 0 + *elevator* connection | Alternative step-free entrance |
| Q8 | C7 → C8: corridor to classroom 19 | Connection *door* | |
| Q9 | One-way doors, card-only doors, doors that are usually locked | Connection note ("kartlı geçiş", "mesai dışı kilitli") | Shown to users as a caveat |

## 3. Measurements to take (tape measure or laser; write on paper)

| Where | Quantity | Unit | Method to note |
|---|---|---|---|
| C3 B1 entrance door, narrowest point when open | clear width | cm | tape_measure / laser_measure |
| C3 threshold | threshold height | mm | tape_measure |
| C3 ramp (and Q1 ramp if found) | slope | percent or degrees | digital_level / inclinometer_app |
| C3 ramp | ramp length | cm | tape_measure |
| Elevator C5 door | clear width | cm | tape_measure |
| Elevator cabin inside | width × depth (write in the note) | cm | tape_measure |
| C8 classroom 19 door | clear width; threshold height | cm; mm | tape_measure |
| C2 and C6 stairs | step count; step height | count; cm | count / tape_measure |
| Narrowest point of C4 and C7 corridors | clear width | cm | tape_measure |
| Optional: each connection | length | m | measuring_wheel / paced_estimate (say which) |

Measure at the narrowest point, door fully open, no furniture moved. Phone camera estimates are **not** measurements.

## 4. Photos

- One clear photo per new checkpoint, standing where a visitor would stand, facing the direction of travel.
- One photo of each measured door (open) and of the ramp from its bottom.
- Elevator: call panel and inside the cabin (floor buttons visible — shows which floors it serves).
- No faces, no screens, no posted personal notices. If people are in view, wait or retake.
- **Panorama opportunities:** C4 elevator corridor, C7 -2 corridor, outside C3. Only a real 360° camera (or app) that saves a **2:1 equirectangular** image counts. iPhone "Pano" mode is *not* a 360° panorama — keep those as ordinary photos.

## 5. Suggested order (≈ 45 min, 2 people)

1. Outside: Q1 (B1 ramp/level path) → measure C3 ramp slope/length, door width, threshold, photos.
2. C1 → C2 (Q2), count C2 steps.
3. Inside -1: Q3, Q4, Q5; corridor width at C4; elevator door and cabin.
4. Ride the elevator (Q6, Q7). Record the -2 exit checkpoint if it exists.
5. Inner stairs C6: step count/height.
6. -2: C7 corridor width, Q8, classroom 19 door width and threshold.
7. Panoramas if a 360° camera is available.

## 6. Part A — recording in the app (on site)

Requires the app signed in as a **contributor** (AccessCapture offers *invite code* when you are not one yet; create a code at the Mac with `pnpm invite:create`) and the phone reaching the server (see 09 §2).

- **New checkpoint:** AccessCapture → T Blok → *Add a checkpoint* → type, name, floor.
- **Connection:** AccessCapture → T Blok → pick the checkpoint you are at → *From here you can reach…* → other checkpoint, mode (Walkway, Door, Ramp, Stairs, Elevator, Not sure), one-way or both ways.
- **Observations with photos:** the normal capture/review flow; confirm only what you checked.
- The app **cannot** yet store lengths or measurements — keep them on paper (Part B).

## 7. Part B — at the Mac afterwards

```bash
cd ~/dev/hackathon/accesslens-backend
# 1. See what a new map version would add and which checkpoints are still unconnected (read-only):
pnpm graph:publish 53a2e98a-904e-8936-8ce6-27fb669542fa
# 2. Publish it (contributor session of the team account that loaded the T Blok tour):
TOUR_HANDLE=accesslens-ekip pnpm graph:publish 53a2e98a-904e-8936-8ce6-27fb669542fa --note "T Blok survey 2026-11-28" --yes
# Roll back if something is wrong (publishes the old snapshot as a new version):
TOUR_HANDLE=accesslens-ekip pnpm graph:publish 53a2e98a-904e-8936-8ce6-27fb669542fa --restore 1 --note "rollback" --yes
```

Measurements go onto the observation they belong to (`POST /v1/observations/{observationId}/measurements`, body `{"quantity":"clear_width","value":92,"unit":"cm","method":"tape_measure"}`; quantities per feature: entrance/door → clear_width, threshold_height; ramp → slope, ramp_length; stairs → step_height, step_count). Use the observation ids from the place detail API. Only tape/laser/level/inclinometer/venue-declared methods count for personal results.

Then re-run the route check: Explore → T Blok → route section → *Plan a route* → T Blok zemin girişi → Sınıf 19, once with the Wheelchair profile and once with no needs.

## 8. Keep separate

The **Demo fixture · Fixture Hall (FX-01)** place is software test data (9 checkpoints, 9 connections, verified route). It is always labelled "Demo fixture" in the app and must never be described as a real building.
