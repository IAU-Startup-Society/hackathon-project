# Phase 00 — Research and Planning

> **Phase status:** DONE (planning deliverables written 2026-11-27; awaiting founder review) · **Last updated:** 2026-11-27

## 1. Objective

Produce evidence-backed product requirements, technical feasibility, architecture, data/API/AI contracts, a deterministic suitability engine, trust requirements, a phased roadmap, hackathon execution and pitch plans, and decision records — **without** building, installing or provisioning anything.

## 2. Scope

**In:** repository and environment inspection (read-only); desk research; the documentation set in `docs/accesslens/`. **Out:** code, dependencies, project initialisation (including `git init`), cloud resources.

## 3. Tasks

| ID | Task | Status | Evidence |
|---|---|---|---|
| P00-T01 | Inspect repository and environment without modifying anything | DONE | Repo empty, not a git repo; macOS 26.5.1, M4/16 GB, Xcode 26.4 (iOS 26.4 SDK, Swift 6.3), Node 24.22.2, pnpm 11.9.0, Docker 29.5.2 (daemon not running), PostgreSQL 17 on 5432, cloudflared, ngrok, xcodegen, ffmpeg; one paired iPhone 13 (not connected) — see [STATUS](../STATUS.md) |
| P00-T02 | Market, user and competitor research | DONE (desk only) | [01](../01-research.md), MKT-* sources |
| P00-T03 | SDG, statistics, standards and Turkish legal context | DONE (desk only; paywalled standards not read) | [01 §4–5](../01-research.md#4-sdg-alignment-evidence-and-statistics), SDG-* |
| P00-T04 | Apple platform feasibility | DONE (docs only; nothing device-tested) | [03 §2](../03-technical-feasibility.md#2-apple-platform), APL-* |
| P00-T05 | AI providers, detection models, prompt-injection evidence | DONE (key claims spot-checked) | [03 §3–4](../03-technical-feasibility.md#3-on-device-detection-models-and-datasets), AI-* |
| P00-T06 | Backend, geodata, infrastructure, costs | DONE | [03 §5, §7](../03-technical-feasibility.md#5-backend-data-and-infrastructure), [16](../16-cost-and-operations.md), GEO-* |
| P00-T07 | Panoramas, 3D, indoor standards, persistent anchors | DONE | [03 §6](../03-technical-feasibility.md#6-panoramas-3d-and-persistent-anchors), PAN-* |
| P00-T08 | Privacy, KVKK/GDPR, trust and safety | DONE (not legal advice) | [10](../10-security-privacy-and-trust.md), PRV-* |
| P00-T09 | Specifications (PRD, UX, architecture, data model, API/AI, engine, spatial, testing) | DONE | [02](../02-product-requirements.md)–[11](../11-testing-and-evaluation.md) |
| P00-T10 | Roadmap, phase files, hackathon plan, pitch, business, costs, decisions, source register | DONE | [12](../12-roadmap.md)–[18](../18-source-register.md), phases 01–08 |
| P00-T11 | Cross-check links, consistency, unsupported claims | DONE (automated link/anchor check; manual consistency review) | [STATUS](../STATUS.md) |
| P00-T12 | Founder review and approval of Phase 01 and blocking ADRs | NOT_STARTED | — |

## 4. Exit gate

Founder approves (or amends) the roadmap and ADR-002, 003, 004, 009, 015; kickoff facts are collected ([13 §1](../13-hackathon-execution.md#1-assumptions-to-confirm-at-the-start)). Then Phase 01 starts.

## 5. Carried forward

Open questions and blockers in [17 §4–5](../17-decisions-and-open-questions.md#4-open-questions-and-validation-backlog); the device/toolchain check is the first action of Phase 01.
