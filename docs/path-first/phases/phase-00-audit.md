# Phase 00 — Audit and baseline (P0)

**Status:** done · **Updated:** 2026-11-28

## Purpose
Find why Live 2.0 painted objects instead of showing a way, establish a reproducible baseline, and settle the research decisions.

## Prerequisites
Live 2.0 committed (`fe01af1`); model fetched; real frames under `accesslens-backend/var/storage/media` (gitignored).

## Affected files
`docs/path-first/01-audit.md`, `02-research-and-decisions.md`; `accesslens-app/scripts/path-first/replay.{sh,swift}`; `scripts/live-eval/evaluate.swift` (`AL_MERGE_OVERLAP`).

## Tasks
- Read live-2 docs, code, screenshots IMG_7161–7167 ✅
- Baseline package tests (≈290 pass) ✅
- Replay harness on 61 real frames ✅
- Labelled evaluation reproduced (63 %/79 %, 0 FP) ✅
- Primary-source research (model, depth, ARKit, Gemini, TR references) ✅

## Tests / evidence
Replay outputs inspected visually (corridor, lab, elevator door, stairs); evaluation numbers identical to Live 2.0 report.

## Exit criteria
Root causes ranked with evidence; no unsupported claims; roadmap written; build status known. **Met.**

## Rollback / fallback
Docs only + developer scripts; nothing shipped to change.

## Limitations
Mac replay only; iPhone unavailable all day.
