# Phase 05 — Cloud semantic fusion

**Priority:** P0/P1 · **Status:** code DONE + tests; live Gemini verified from the Mac; phone path pending · **Updated:** 2026-11-28

**Done.** Stateless route and prompt (04); server-side key, validation, re-encode, no image logging, limits, budget, deadline; client sends ≤ 768-px frame of the **last analysed** frame + local detections; fusion by track ref then IoU against the track's box *at that frame*; answers older than 6 s or from another AR session dropped; unmatched observations listed as "not located" (dashed approximate box only while the camera turned < ~5°); local detections never erased by cloud omissions; fixture answers labelled.

**Measured.** 1.36–1.85 s per call, ≈ $0.0014/call (n = 6, Mac). Old vs new prompt evidence in 00 §3.

**Pending.** Latency percentiles and calls/min from the phone; DB-backed usage; panorama (AccessView) semantic reuse is separate and not started.
