# 16 — Cost and Operations

> **Status:** estimates from published prices (2026-11-27); nothing provisioned or billed · **Last updated:** 2026-11-27
> **Owns:** cost assumptions and scenarios, deployment options, cost controls, operational runbook basics, scaling triggers.
> **Sources:** prices from [03 §4–5](03-technical-feasibility.md#4-multimodal-ai-providers) and [18](18-source-register.md) (AI-*, GEO-35–GEO-44). Prices exclude VAT and change often; re-check before committing money.

---

## 1. Unit costs used

| Item | Unit cost | Source |
|---|---|---|
| Keyframe analysis — `gemini-4-hydrogen` (recommended MVP) | ≈ $0.0099 per analysis | AI-13 ([03 §4.2](03-technical-feasibility.md#42-cost-per-keyframe-analysis)) |
| Keyframe analysis — `gemini-3.5-flash-lite` (A/B candidate) | ≈ $0.0028 | AI-13 |
| Keyframe analysis — `claude-haiku-5-5` (fallback) | ≈ $0.00065 | AI-27 |
| R2 storage | $0.015 per GB-month; 10 GB-month free; egress free | GEO-35 |
| R2 operations | Class A $4.50 / M (1 M free/month); Class B $0.36 / M (10 M free/month) | GEO-35 |
| Keyframe size / panorama size / thumbnail | ~0.3 MB / ~4 MB / ~0.03 MB (assumptions) | — |
| API container | Fly.io shared-cpu 1 GB in Frankfurt ≈ $7.73/month; Render $7 (512 MB) | GEO-40, GEO-41 |
| PostgreSQL + PostGIS | Neon free tier (1 GB); Fly Postgres Developer $4; Render from $6; Neon Launch $0.106/CU-hour | GEO-40, GEO-41, GEO-43 |
| HTTPS tunnel | Cloudflare quick tunnel: free, testing only | GEO-45 |

Analysis cost assumes one 1024×768 image, ~1,500 instruction tokens and ~800 output tokens (thinking included). Thinking effort is the largest swing factor; measure real token usage from `ai_analyses` rows.

## 2. Scenarios

| Scenario | Assumptions | AI | Storage | Compute + DB | Monthly total (approx.) |
|---|---|---|---|---|---|
| **Hackathon prototype** | ~200 analyses; ~300 keyframes, ~30 panoramas/photos | Hydrogen: ~$2 (Flash-Lite ~$0.56) | 0.2 GB → free tier, $0 | Laptop + tunnel: $0; or Fly + Neon free: ~$8 prorated | **≈ $2–10** |
| **Campus pilot** | 50 contributors, ~2,000 analyses/month, 500 viewers; ~2 GB new media/month | Hydrogen ~$20; Flash-Lite ~$6 | Month 12 (24 GB): ≈ $0.21 | Fly 1 GB Frankfurt + Neon free ≈ $8; or Fly + Fly Postgres ≈ $12; Render ≈ $14.50 | **≈ $15–40** |
| **Early scale** | 10k MAU, 50,000 analyses/month, ~70 GB new media/month | Hydrogen ~$497; Flash-Lite ~$139; Haiku ~$33 | Month 12 (840 GB): ≈ $12.45 on R2 (≈ $50 on S3 Frankfurt with egress) | 2 API instances ≈ $15.50 + managed Postgres ≈ $44–46 | **≈ $110–570** depending on the model |

Not included: server-side redaction models (GPU or CPU time), error tracking, backups beyond provider defaults, legal costs, Apple Developer Program fee, a 360° camera, annotation work for evaluation datasets, staff time.

## 3. Cost controls

1. **Global daily AI budget** per environment, enforced before every provider call (`503 analysis_budget_exceeded`), plus provider-side spend caps (Gemini Tier 1 and Claude/OpenAI usage tiers have monthly limits) [AI-20, AI-31].
2. **Per-user limits:** guests 20/day, contributors 200/day, 6/minute, one concurrent analysis ([07 §3.3](07-api-and-ai-contracts.md#33-rate-limits-and-budgets)).
3. **Analyse on tap only** in the MVP; the later automatic mode is throttled and capped ([09 §3.6](09-spatial-experience.md#36-throttling-battery-heat-for-the-p2-automatic-mode)).
4. **Image size discipline:** ≤ 1536 px keyframes; Gemini caps image tokens per resolution setting [AI-15].
5. **Low thinking effort** for the analysis call; measure, do not assume.
6. **Prompt caching** of the fixed instruction prefix where the provider supports it (minimum prefix sizes apply).
7. **Storage lifecycle:** purge unpublished scans after 7 days; thumbnails for lists; 4096 × 2048 panoramas by default.
8. **Model A/B before scaling:** if `gemini-3.5-flash-lite` localises comparably, it cuts analysis cost by ~3.6×.

## 4. Deployment options

| Option | When | Pros | Cons |
|---|---|---|---|
| Laptop + Docker/Homebrew PostGIS + Cloudflare quick tunnel | Development, hackathon fallback | Free, fast | Laptop and its network on the critical path; testing-only tunnel |
| Fly.io (Frankfurt) API + Neon (Frankfurt) PostGIS + R2 | Hackathon demo, pilot | Cheap, EU region near Türkiye, PostGIS available | Fly Postgres needs PostGIS enabled at creation; free tiers have limits |
| Render (Frankfurt) web + Postgres | Alternative | Simple | Free Postgres expires after 30 days |
| Hetzner VPS (EU) self-managed | Cost-sensitive pilot | Lowest price | Ops burden (backups, patches, TLS) |

No provider reviewed has a region in Türkiye; Frankfurt is the nearest common choice [GEO-40–GEO-44]. Data-location requirements from legal review ([10 §10](10-security-privacy-and-trust.md#10-questions-for-legal-counsel)) may change this.

## 5. Operations basics

| Area | Hackathon | Pilot (Phase 06–08) |
|---|---|---|
| Health checks | `/v1/health`, `/v1/ready` before the demo | Uptime monitoring and alerts |
| Logs | Structured logs, local or platform console | Retention 14 days, redaction verified |
| Cost monitoring | SQL over `ai_analyses` (count, tokens, estimated cost) | Daily budget alerts |
| Backups | None needed for demo data beyond seed scripts in git | Daily backups, point-in-time recovery, restore drill |
| Incidents | Fallback matrix ([13 §7](13-hackathon-execution.md#7-fallback-matrix)) | Incident and breach playbook (72-hour KVKK notification path) |
| Releases | Direct device install | TestFlight; staged rollout |
| Data retention jobs | Manual purge script | Scheduled jobs (Phase 06) |

## 6. Scaling triggers

| Trigger | Action |
|---|---|
| p95 analysis latency > 12 s or provider timeouts > 5 % | Move to asynchronous analysis (jobs), review model and image size |
| > 1 analysis/s sustained | Job queue with concurrency control; consider batching non-interactive work |
| Database CPU > 70 % or slow viewport queries | `place_fact_cache`, query review, larger instance |
| Media > 100 GB or heavy panorama traffic | CDN, multi-resolution tiles |
| Moderation queue > 2 days old | More moderators, stricter new-account limits |
| Monthly AI cost > budget | Switch to cheaper model after evaluation; tighter caps |
