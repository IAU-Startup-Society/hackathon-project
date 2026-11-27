# 01 — Research: Market, Users, Evidence and Context

> **Status:** desk research completed 2026-11-27 (no user interviews yet) · **Last updated:** 2026-11-27
> **Owns:** competitive landscape, user-needs evidence, SDG and statistical evidence, standards and legal context for accessibility measurement, open data sources, pilot context, differentiation, research limits.
> **Sources:** IDs refer to [18 Source register](18-source-register.md) (MKT, SDG, GEO, PRV, AI). Technical evidence is in [03](03-technical-feasibility.md).

---

## 1. Method and limits

Seven parallel desk-research passes on 2026-11-27 (web search + official pages), plus spot checks of key claims. Limits: web-search quotas ran out late in several passes (some items are secondary or unverified and are marked); no trademark databases were searched; paywalled standards (TS 9111, ISO 21542, EN 17210) were not read — their values come from legislation and Ministry guidance; markets outside English, German and Turkish were not checked; **no people with lived experience were consulted yet**, so every user-related statement below is from literature, not our own research.

## 2. Competitive landscape

| Product | What it does | Data model | Personalisation | Indoor / AR | Notes |
|---|---|---|---|---|---|
| Google Maps | Five binary wheelchair attributes (entrance, restroom, seating, parking, elevator) with stated definitions, e.g. entrance ≈ 1 m wide and step-free; 50 M+ places with info (2024) [MKT-01, MKT-02] | Owners + users | Global "emphasize accessibility" toggle; wheelchair transit routes | No | Binary, no measurements, no per-claim provenance; country coverage varies |
| Wheelmap / accessibility.cloud | OSM-based traffic-light wheelchair ratings; 2 M+ places; A11yJSON API [MKT-04–MKT-07] | Crowd + partners | No | No | Native app last updated 2021 |
| AccessNow | Community reviews with features; AI place summaries (2025) [MKT-08, MKT-09] | Crowd | Filters | No | — |
| Euan's Guide | Staff-checked reviews by disabled people and carers; first app Oct 2026 [MKT-19, MKT-20] | Crowd + moderation | Reviewer-needs filters | No | UK |
| Sociability | UK venues (~20k), personalisation, live crowd reports, AI from photos (2026) [MKT-23–MKT-26] | Mappers, crowd, venues | Yes | No | Closest UK rival on AI + personalisation |
| **Ginto** (CH) | Objective data (e.g. door widths in cm) graded per needs profile (0–3) [MKT-38, MKT-39] | Professional, owner, community | Yes | No | **Closest to deterministic profile-based suitability** |
| AccessAble (UK) | Professional "Detailed Access Guides" with measurements and photos; surveyors "do not judge access"; venue pays from £165–£340 + VAT [MKT-17, MKT-18] | Professional | No | Photos | High quality, limited, paid |
| Wheel the World | "Accessibility Match" of traveller profile vs 200+ data points (hotels) [MKT-40] | Trained mappers | Yes | Photos | Travel only |
| Project Sidewalk | 3.4 M+ crowd labels on Street View imagery in 50+ cities; AI validation in production; CC0 data [MKT-10–MKT-12] | Crowd + AI | Partial | No (outdoor) | Türkiye not covered |
| AccessMap (UW Taskar) | Pedestrian routing with incline/curb profiles; OpenSidewalks data [MKT-13–MKT-16] | Open data + ML + vetting | Yes | Indoor beta | **Name collision** with our "AccessMap" |
| Apple Magnifier | On-device Door Detection etc. on LiDAR iPhones [MKT-27–MKT-29] | — | No | Live, not stored | Not an API; for blind/low-vision users |
| Be My Eyes, Seeing AI, Lookout | Camera assistants for blind/low-vision users [MKT-30–MKT-32] | Volunteers / AI | No | Live | Do not record place accessibility |
| GoodMaps, Mappedin | Indoor maps with step-free routing per venue [MKT-33, MKT-36] | Venue surveys | Step-free | Indoor | Venue SaaS |
| Matterport + audit vendors | 3D digital twins; vendors sell ADA-style audits from scans [MKT-34, MKT-35] | Professional capture | No | 3D | Viewer accessibility, not place accessibility |
| Vision Access AI | Video → AI accessibility report (claims measurements) [MKT-41] | AI | Claimed | No | Accuracy unproven |
| RASSAR (CHI 2024, research) | Live AR on LiDAR iPhones + YOLO; 20 issue types; user confirms/deletes in AR; P/R 0.79/0.73 with participants [MKT-43, MKT-44] | AI + user | Rules in JSON | **Live AR** | Home-scale, data not shared |
| Accessibility Scout (UIST 2025, research) | LLM models a user's needs and scans photos [MKT-45] | AI | Yes | No | Prototype |
| Turkish initiatives | Bursa "Engelsiz Kulüp" accessible-places map; Susurluk rest-stop guide; Eriş360 app; Trakya University "Kampüs 4.0"; Selçuk students' TS 9111-based campus map (MIT, unreleased) [MKT-58–MKT-62] | Municipal / crowd / student | Filters | No | No AR, AI detection or tours found |

## 3. User needs evidence

- **Different mobility aids, different barriers.** 190 users of canes, walkers, scooters and manual and powered wheelchairs rated 52 barrier images differently by device; "existing mapping tools fail to address the varied experiences of different mobility device users" [MKT-54].
- **Measurements matter for less mobile users.** Wheelchair users exploring virtual tours found them more feasible than visits or photos; less mobile users needed "specific measurements of widths and heights"; ADA labels were "coarsely grained" [MKT-55]. Photos, video and 360° tours "often fall short" on individual details [MKT-56].
- **Information before leaving home is hard to get.** Euan's Guide survey 2025 (4,000+ respondents, UK, self-selected): 47 % find it hard to get access information before leaving home, 42 % avoid venues without it, only 13 % feel confident visiting new places; 2024 (6,000+): 77 % found venue websites misleading, confusing or inaccurate [MKT-21, MKT-22].
- **Format preferences** depend on the type of disability and support needs; text + floor plan + photos preferred (accommodation study) [MKT-53].
- **Built environment limits participation.** Inaccessible transport limits persons with disabilities up to 15 times more than the general population; in a Chicago study, adults with lower-extremity impairment had over four times the odds of severe mobility disability when at least one street was in fair or poor condition [SDG-08, SDG-14].
- **Evidence gaps:** information needs of stroller users and people with limited stamina; field accuracy of Google's attributes. Treat related product choices as hypotheses ([15 §3](15-business-and-impact.md#3-participatory-design-and-validation)).

## 4. SDG alignment evidence and statistics

**Targets (exact wording, UN framework after the 2026 refinement [SDG-01]):**

- **10.2** "By 2030, empower and promote the social, economic and political inclusion of all, irrespective of age, sex, disability, race, ethnicity, origin, religion or economic or other status." Indicator 10.2.1 measures income below 50 % of the median (disaggregated by disability).
- **11.7** "By 2030, provide universal access to safe, inclusive and accessible, green and public spaces, in particular for women and children, older persons and persons with disabilities." Indicators 11.7.1 (open-space share of built-up area) and 11.7.2 (harassment), both disaggregated by disability.
- **11.2** accessible transport "with special attention to the needs of … persons with disabilities and older persons"; indicator 11.2.1 is about convenient access to public transport [SDG-01, SDG-02].
- **11.3** inclusive urbanisation and "participatory … planning"; 11.3.2 counts cities with civil-society participation structures.
- **4.a** disability-sensitive education facilities; **indicator 4.a.1 covers schools, not universities** [SDG-02].
- **CRPD Art. 9**: measures "shall include the identification and elimination of obstacles and barriers to accessibility" in buildings, roads, transport and other facilities; Türkiye ratified the CRPD on 28 Sep 2009 [SDG-03, SDG-04]. The CRPD Committee (2019) noted "limited progress" on Türkiye's accessibility deadlines and asked for a road map "on the basis of detailed data" [SDG-06].

**What AccessLens can honestly claim:** it contributes to the *intent* of targets 11.7 and 10.2 (and 11.3 through structured evidence for participatory improvement), and implements CRPD Art. 9's "identification of obstacles and barriers" at community scale. **It does not move any official indicator.** 11.2 is not claimed (no transit features). 4.a can be mentioned only for the campus pilot narrative, without claiming its indicator.

**Statistics to quote (and how):**

| Figure | Exact statement | Source | Do not misuse as |
|---|---|---|---|
| 1.3 billion | "An estimated 1.3 billion people experience significant disability. This represents 16% of the world's population, or 1 in 6 of us." (all impairment types, 2021 data) | SDG-07, SDG-08 | Wheelchair or mobility users; our market |
| 80 million | "at least 80 million people (or 1% of the world's population) are likely to require a wheelchair"; 65–95 % of them lack access | SDG-10, SDG-11 | Users of the app |
| 2.5 billion | People needing one or more assistive products (includes glasses, hearing aids) | SDG-09 | Mobility figure |
| Türkiye 3.3 % | TÜİK 2011: 2,313,000 people aged 3+ (3.3 %) have a lot of difficulty or cannot walk or climb stairs; 6.9 % have at least one disability | SDG-16 | Current figure (it is from 2011) |
| Türkiye 6.0 % | Turkey Health Survey 2025 (15+): difficulty going up/down stairs 6.0 % (women 8.3 %, men 3.7 %) | SDG-17 (secondary) | Comparable to 2011 (definitions differ) |
| Türkiye registry | 2,511,950 people in the national disability data system; orthopaedic 13.78 % of typed records | SDG-16 | Complete or current count |
| UN DESA 2024 | 43 % of persons with disabilities in developing countries consider transport inaccessible; the report recommends exploring crowdsourced data to monitor accessibility of public spaces | SDG-13 | — |

## 5. Accessibility measurement standards and legal context

**Türkiye** [SDG-18–SDG-26]:
- Law No. 5378 (2005) Art. 7 requires compliance with accessibility standards in planning, design, construction, licensing and inspection; provisional Art. 2 gave existing public buildings, roads, sidewalks and open areas until **7 July 2013** to become accessible.
- The Accessibility Monitoring and Inspection Regulation (2013) sets up provincial commissions (governor-chaired, with disability organisations) that inspect, fine and issue **accessibility certificates**; decisions can use photos but certification needs an on-site inspection. 3,112 certificates were issued 2014–2022 (only 31 for open areas).
- **TS 9111 (buildings, 2023 edition cited by the Ministry)** is mandatory through the zoning regulation (*Planlı Alanlar İmar Yönetmeliği* Art. 30(9)); **TS 12576** (urban roads) is mandatory in public procurement. Both are paywalled.
- Key values in the zoning regulation: **maximum ramp slope depends on rise — ≤ 15 cm: 1:12 (8 %); 16–50 cm: 1:14 (7 %); 51–100 cm: 1:16 (6 %); > 100 cm: 1:20 (5 %)**; handrails at 0.90 m and 0.70 m; building entrance doors ≥ 1.50 m (one leaf ≥ 1.00 m), other doors ≥ 0.90 m, no door thresholds; elevator cabin narrow side ≥ 1.20 m, door ≥ 0.90 m.
- Ministry guidance (2024): accessible route ≥ 90 cm; corridors ≥ 120 cm; 150 cm turning circle; ramp width ≥ 100 cm with 150×150 cm landings; thresholds avoided (≤ 1.3 cm bevelled if unavoidable).

**International references (each applies only in its jurisdiction):** US 2010 ADA Standards — ramp running slope ≤ 1:12, door clear width ≥ 32 in (815 mm), route ≥ 36 in (915 mm), turning circle 60 in (1525 mm), thresholds ≤ ½ in, handrails both sides when rise > 6 in [SDG-27]; UK Approved Document M — ramp gradient by flight length (1:20 to 1:12), public external doors 1000 mm [SDG-28]; ISO 21542:2021 and EN 17210:2021 exist but were not read [SDG-29, SDG-30].

**Consequences for AccessLens:** thresholds are user-set preferences prefilled from labelled references; the engine never claims compliance; Turkish ramp references vary with rise, so a slope reference must show the rise condition; legal findings belong to the provincial commissions — our evidence can at most support a citizen's application to a commission ([08 §1](08-accessibility-engine.md#1-rules-that-cannot-be-broken)).

## 6. Open data sources

OpenStreetMap accessibility tags exist but are sparse in Türkiye (~15,300 objects with `wheelchair=*`) and noisy; ODbL share-alike applies to merged databases [GEO-01–GEO-07]. Turkish municipal open data (İBB, İzmir, Ankara) is licensed for reuse with attribution but has no place-accessibility dataset; the Ministry's accessibility certificates are not published as data [GEO-12–GEO-16]. A new geodata permit regulation (2026) needs legal review [GEO-17]. Strategy: [ADR-011](17-decisions-and-open-questions.md#adr-011--map-and-place-data-strategy).

## 7. Pilot context: a university campus in Türkiye

- Every Turkish university has a **disability student unit** reporting to the rector's office, which must ensure the campus, its buildings and open areas are accessible and reports to YÖK annually [SDG-33].
- **YÖK's Barrier-Free University Awards** include an **orange flag for physical accessibility**, applied for per faculty or campus with 10–30 photos, with the disability unit's representative; possible on-site inspection; valid three years; granted directly to institutions holding a TS 9111 certificate or the Ministry's accessibility certificate [MKT-63, SDG-32].
- Implication: a campus pilot can offer the disability unit structured, dated evidence and barrier reports that support its own work (never as an official audit). Research with participants needs rector-office permission and ethics-committee approval (standard practice; YÖK's directive was not read) and explicit consent for any health data.

## 8. Evidence on AI reliability

- Calibrated VLM uncertainty for sidewalk width ≈ ±1 m and slope ≈ ±3.6–5° — too coarse for accessibility thresholds [AI-40].
- VLM boxes are looser than specialist detectors; recent Gemini models lead grounding benchmarks; open VLMs are near chance on obstacles [AI-39, AI-42, AI-43].
- Live AR detection with user confirmation (RASSAR, with LiDAR and a trained detector) reached precision/recall 0.79/0.73 with participant scans [MKT-43].
- Crowdsourcing quality improves with multiple labellers; absence labels are much less precise than presence labels [PRV-28, PRV-29].
- Printed-text prompt injection is a real attack on vision-language systems [AI-45].

## 9. Differentiation and what is new

**Every component exists somewhere:** live AR with confirmation (RASSAR), AI from photos (Sociability, Vision Access AI, Accessibility Scout), profile-based suitability on measured data (Ginto, Wheel the World, AccessMap), community evidence (Wheelmap, AccessNow, Euan's Guide), indoor evidence with measurements (AccessAble, Matterport audits).

**What we did not find (desk research, Nov 2026):** a publicly available product that combines (1) on-site AR capture where AI proposals are confirmed by a person and anchored in place, (2) deterministic suitability per user-defined needs with explicit unknowns, (3) community evidence with provenance and verification tiers, and (4) connected indoor walkthroughs whose hotspots are the same evidence records. Walker/rollator and limited-stamina profiles were absent from the product profiles we verified. Nothing comparable was found in Türkiye.

**Safe wording:** "To our knowledge, based on desk research in November 2026, no publicly available product integrates on-site AR capture, personal needs-based evaluation, provenance-tracked community evidence and indoor walkthroughs. AccessLens builds on research such as RASSAR and products such as Ginto." Never "the first".

**Highest-value problem:** before a visit, people cannot tell whether the *whole visit* fits *their* needs, because labels are binary, entrance-centric, unverified and stale. **Assumptions to validate:** (a) people trust evidence with dates and tiers more than labels; (b) contributors will capture at checkpoint level if the flow is fast; (c) AR is mainly a capture and verification tool, while planning value comes from the map, the personal result and the tour; (d) institutions will act on structured evidence.

**Name collisions** (not legal advice): "AccessLens" — CHI 2024 research system and a live community map; "AccessMap" — UW Taskar Center product; others low to moderate risk [MKT-47–MKT-52]. See [ADR-018](17-decisions-and-open-questions.md#adr-018--product-and-module-names).
