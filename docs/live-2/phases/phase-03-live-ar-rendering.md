# Phase 03 — Object-shaped live visualisation

**Priority:** P0/P1 · **Status:** code DONE; Simulator photo-mode screenshots; AR overlay on device pending · **Updated:** 2026-11-28

**Objective.** Replace point markers with silhouettes that mean something, minimal and stable UI.

**Done.**
- [x] `LiveOverlayUIView`: one RGBA mask texture at model resolution (linear filtering), shape layers per style, ≤ 4 labels nudged apart, cloud-only approximate boxes dashed + "approximate" (`LiveOverlayView.swift`)
- [x] Styles never colour-only: red solid + ⚠ (in the path), amber dashed + ! (possible), green outline + ✓ (may help, only from evidence), white dotted + ? (unclear), grey thin (outside, diagnostic) ; high contrast thicker/opaque with *Increase Contrast*
- [x] No animations (Reduce Motion safe); overlay hidden from VoiceOver, summary rows carry the same text
- [x] HUD: LIVE/PAUSED chip, "Assess for…" menu (profile/templates, alerts, live cloud, diagnostics), pause/resume, summary of ≤ 3 items with source ("On-device", "+ cloud", "+ demo cloud result") and explanation (`LiveHUD.swift`)
- [x] Optional haptics (default on) and spoken alerts (default off), 4 s cooldown, 20 s per object
- [x] Photo mode draws the same masks on the analysed photo (`PhotoSegmentationOverlay.swift`)
- [ ] Device check: alignment, label legibility in sunlight, VoiceOver flow

**Not done (by design).** World-space labels for dynamic objects (they move; 2D tracking instead). Existing RealityKit markers remain for reviewed findings only.

**Evidence.** Simulator screenshots (xcresult attachments): stairs silhouette amber with "level change ahead"; chairs drawn neutral "outside the estimated path".

**Stabilisation pass (2026-11-28).** One-frame faint fade-out outline for missed objects; "position unclear" drawn only in the lower-central area; diagnostics panel (*Show measurements*); *About live detection* sheet with model, limits and licence; empty-state copy fixed. Alignment on the phone still **not verified**.
