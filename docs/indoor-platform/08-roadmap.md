# 08 — Roadmap

Smallest honest vertical slice first: real capture/import → reviewed publish → another user's map → viewer → personalised route assessment → manual navigation → reports. Phase files in [phases/](phases/).

| Phase | Scope | Priority | Depends on | State (see STATUS) |
|---|---|---|---|---|
| 00 | Audit, research, architecture | — | — | DONE |
| 01 | Graph versions, connection evidence, lengths, publication | P0 | 00 | DONE (code + tests) |
| 02 | Native 360° viewer, journey-preview entry, place-page route card | P0 | 01 | Code in progress/done — see STATUS |
| 03 | Deterministic routing, route UI, journey preview | P0 | 01 | Engine + API DONE; iOS see STATUS |
| 04 | Manual checkpoint navigation (P0); QR checkpoint pick (P1); aligned AR (P1, blocked on venue frame) | P0/P1 | 03 | Manual flow see STATUS; AR **blocked** |
| 05 | Reports, confirmation, polling, route invalidation | P1 | 01 | API DONE; iOS see STATUS |
| 06 | Device validation (iPhone 13), T Blok survey of connections, demo | P0 | 01–05 | **Needs founder + phone + venue** |
| 07 | Stitching, relocalization, offline packs, LiDAR/RoomPlan, splats, Ask the Place, institutions | P2 | 06 | Research only |

Gates: a phase is DONE only with evidence in its phase file. Physical capture, device performance and on-site validation can only be marked DONE by a run on the iPhone 13 at the venue.
