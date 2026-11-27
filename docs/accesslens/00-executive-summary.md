# 00 — Executive Summary

> **Status:** planning complete, nothing built yet · **Last updated:** 2026-11-27 · Audience: teammates, judges, future contributors.

## The problem

A building can be labelled "wheelchair accessible" and still have a steep ramp, a narrow restroom door, a broken elevator or a blocked corridor. Whether a place works depends on **the person** (a cane user and a wheelchair user need different things), on **the whole visit** (entrance → elevator → room → restroom), and on **today** (obstructions and broken lifts come and go). In a large UK survey, 47 % of disabled respondents found it hard to get access information before leaving home and only 13 % felt confident visiting new places [MKT-21]. Research shows that users of different mobility aids perceive the same barriers differently and that coarse labels are not enough [MKT-54, MKT-55].

## Mission and thesis

**AccessLens — See the world differently.** Make the physical world more understandable, discoverable and accessible for people with diverse mobility needs.

**Thesis:** accessibility is personal, it is a chain, and it is perishable. AccessLens turns **camera-captured, human-confirmed evidence** into **personal, explainable results** for the whole visit — visible in AR on site, on the map before leaving, and inside the venue through a remote walkthrough.

## How it works (one evidence model, three experiences)

1. **AccessLens AR (Lens).** A contributor points an iPhone at an entrance and taps Analyze. Our backend asks a multimodal AI model for *visible* features only (steps, handrails, ramp, door type…) — never widths, slopes or compliance. Suggestions are anchored in the live camera view and must be **confirmed by a person** before they count.
2. **AccessMap (Explore).** Real places on a native map. Each place shows the evidence (who confirmed it, when), and a **deterministic personal result** for the user's own needs profile: *meets your must-haves*, *can't confirm*, or *barrier* — with reasons. Unknown is never shown as accessible.
3. **AccessView (Tours).** A connected photo walkthrough (360° when real spherical images exist) of a venue's interior; hotspots open the same evidence records.

Supporting modules: **AccessDNA** (editable needs profiles, kept on the device), **AccessCapture** (guided contribution), **AccessChain** (checkpoint-to-checkpoint visit model), **AccessReport** (shareable improvement reports), **AccessImpact** (honest, deduplicated contribution counts).

## What is new

Each component exists somewhere (live AR with confirmation in research; profile-based grading in Switzerland's Ginto; community maps such as Wheelmap). In our November 2026 desk research we did not find a publicly available product that **integrates** on-site AR capture, personal needs-based evaluation with explicit unknowns, provenance-tracked community evidence, and indoor walkthroughs tied to the same evidence — nor anything comparable in Türkiye ([01 §9](01-research.md#9-differentiation-and-what-is-new)). We do not claim to be the first.

## SDG alignment

Primary: **SDG 11.7** (universal access to inclusive and accessible public spaces, explicitly naming persons with disabilities) and **SDG 10.2** (inclusion irrespective of disability). AccessLens also applies CRPD Article 9's call to identify and eliminate barriers, and follows the UN DESA 2024 recommendation to use crowdsourced data to monitor accessibility of public spaces [SDG-01, SDG-03, SDG-13]. We contribute to these targets' intent; **we do not claim to move official SDG indicators**, and we do not claim SDG 11.2 (no transport features).

| Feature | SDG 10.2 (inclusion) | SDG 11.7 (accessible public spaces) | SDG 11.3 (participatory planning) | Evidence of contribution |
|---|---|---|---|---|
| AccessDNA + personal results | ✓ equal access to information for planning participation | ✓ | | Coverage and unknowns per place |
| AccessMap with evidence | ✓ | ✓ | | Places with confirmed evidence |
| Lens + AccessCapture | | ✓ identifies barriers (CRPD Art. 9) | ✓ citizen evidence | Published observations |
| AccessView tours | ✓ remote assessment before a visit | ✓ | | Published tours |
| AccessReport | | ✓ barrier removal | ✓ structured input to institutions | Reports shared; barriers verified resolved (Phase 06) |
| AccessImpact | | | ✓ transparency | Deduplicated counts |

## Hackathon MVP (one day)

**P0:** real iPhone → Analyze a keyframe through our backend → ≥ 1 real world-anchored marker (or honest tap-to-place) → confirm → publish to a real campus place → map pin and place detail with evidence → switch between wheelchair, walker and cane profiles and watch the result change with reasons → a three-stop photo walkthrough with evidence hotspots. **P1:** 360° viewer, improvement report, chain view, impact counts. Details: [13](13-hackathon-execution.md).

**Stack:** native iOS (Swift, SwiftUI, ARKit, RealityKit, MapKit), TypeScript NestJS backend, PostgreSQL + PostGIS, Cloudflare R2, a multimodal AI provider behind an adapter (Gemini recommended for its documented bounding boxes). Details: [05](05-system-architecture.md), [17](17-decisions-and-open-questions.md).

## Honesty commitments

Every AI result is a suggestion until a person confirms it; every fact shows who and when; unknowns stay unknown; demo fixtures and recorded results are labelled; AccessLens is an information aid, not a navigation or safety device, and never certifies compliance.

## Next step

Founder review of the roadmap and decisions, then Phase 01 ([phase-01](phases/phase-01-foundation.md)): check the iPhone's iOS version against the installed Xcode, then build the walking skeleton.
