# Live 2.0 labelled evaluation set

`annotations.json` — 11 real frames from earlier iPhone captures at İAÜ Florya T Blok (permission recorded in the main STATUS), identified by SHA-256; the images stay in `accesslens-backend/var/storage/media` (gitignored, never committed: some contain people, who are marked `ignore` and are never sent anywhere for evaluation).

- Boxes `[x0, y0, x1, y1]`, upright-normalised, drawn visually from 10 % grid overlays — approximate; no pixel masks.
- `optional`: not counted as missed; detections on it are not false positives. `unsupported`: category the on-device model has no label for (cable, threshold, handrail, narrow passage). `path`: `in` / `edge` / `away` relative to the walkway ahead.
- Revision 2026-11-28: 3 objects added after reviewing the first run's false positives (annotation omissions); both runs are reported in 05 §2.

Run: `accesslens-app/scripts/live-eval/run-eval.sh` (needs the model and the frames). Results are indicative only (11 frames, one annotator, rules tuned on the same set).
