# 18 — Source Register

> **Status:** compiled during the planning run · **Last updated:** 2026-11-27 · **All sources accessed 2026-11-27** unless noted.
> **Owns:** every external source cited in this documentation, the claims it supports, and its limitations.

## How this register was built

- Research was carried out on 2026-11-27 by seven parallel desk-research passes (market, SDGs/statistics/standards, Apple platform, AI providers and detection, geodata/backend/infrastructure, panoramas/3D/indoor, privacy/legal/trust), using web search and page fetches, plus spot checks of key claims by the lead author. Nothing here was tested in code.
- **Status codes:** **V** = read on an official or primary page; **S** = credible secondary source; **U** = could not be confirmed (search snippet only, page blocked, or ambiguous) — treat as unverified. "Summariser" means the page was read through a summarising fetch tool rather than as raw text, which can lose detail.
- "n/s" = no publication or update date shown on the page.
- IDs are prefixed by research track (MKT, SDG, APL, AI, GEO, PAN, PRV) so that tracks can be updated independently. Documents cite them as `[MKT-14]`.
- Some providers' documentation moved domains in 2026 (for example OpenAI docs at developers.openai.com, Gemini docs at aistudio.google.com/docs, Claude docs at platform.claude.com/docs). URLs below are as accessed.
- One fetched vendor page (Gemini pricing) contained embedded instructions aimed at AI tools; they were ignored. This is noted as a real-world example of the prompt-injection risk handled in [07 §5](07-api-and-ai-contracts.md#5-keyframe-analysis-contract).

---

## MKT — Market, competitors, user evidence, names

| ID | Source (publisher) | URL | Date | Supports | St. | Limitations |
|---|---|---|---|---|---|---|
| MKT-01 | Find wheelchair-accessible places (Google Maps Help) | https://support.google.com/maps/answer/9882117 | n/s | Five binary attributes and their definitions; contribution via edits and reviews; "Emphasize accessibility" setting; coverage "certain countries only" | V | No provenance per claim; Türkiye coverage not confirmed |
| MKT-02 | 8 new accessibility updates across Lookout, Google Maps and more (Google blog) | https://blog.google/outreach-initiatives/accessibility/ai-accessibility-update-gaad-2024/ | 2024-05-16 | 50 M+ places with accessibility info; owner and community sources | V | Corporate post |
| MKT-03 | Google displaying accessibility information more prominently (Disability Scoop) | https://www.disabilityscoop.com/2023/05/26/google-displaying-accessibility-information-more-prominently/30402/ | 2023-05-26 | Wheelchair icon shown by default | U | Page returned 403 |
| MKT-04 | Wheelmap project page (Sozialhelden) | https://sozialhelden.de/project/wheelmap | n/s | OSM-based traffic-light ratings since 2010; 2 M+ places; partner data; donations/grants | V | Inconsistent partner counts on the page |
| MKT-05 | Wheelmap on the App Store (DE) | https://apps.apple.com/de/app/wheelmap/id399239476 | v5.1.0, 2021-04-20 | Native app not updated since 2021 | V | Inference that it is unmaintained |
| MKT-06 | accessibility.cloud repository (Sozialhelden) | https://github.com/sozialhelden/accessibility-cloud | n/s | A11yJSON exchange format and API | V | — |
| MKT-07 | Wheelmap.org (Wikipedia) | https://en.wikipedia.org/wiki/Wheelmap.org | n/s | Rating categories (green/yellow/red/grey) | S | Tertiary source |
| MKT-08 | AccessNow on the App Store (GB) | https://apps.apple.com/gb/app/accessnow/id1485306841 | v3.4.0 | Community reviews with features; v3.1 "AI Accessibility Assistant" summaries; privacy labels | V | — |
| MKT-09 | AccessNow homepage | https://accessnow.com | n/s | MapMissions events; "Verified" programme named | V | Verification not explained |
| MKT-10 | Project Sidewalk repository (UW Makeability Lab) | https://github.com/ProjectSidewalk/SidewalkWebpage | n/s | 50+ cities; 3.4 M+ labels; AI validation in production; MIT code | V | "10 countries" but 9 listed; Türkiye absent |
| MKT-11 | Project Sidewalk API docs | https://sidewalk-dc.cs.washington.edu/api | n/s | Data under CC0 | V | API in preview |
| MKT-12 | Project Sidewalk page (Makeability Lab) | https://makeabilitylab.cs.washington.edu/project/sidewalk/ | news to 2026-11-16 | Recent activity | V | — |
| MKT-13 | AccessMap (UW Taskar Center) | https://tcat.cs.washington.edu/accessmap/ | n/s | Profiles (manual/powered wheelchair, cane, custom), incline limits, curb avoidance; indoor beta | V | — |
| MKT-14 | Taskar project: accessible routes across Washington State (UW CREATE) | https://create.uw.edu/taskar-project-helps-pedestrians-find-accessible-routes-all-over-washington-state/ | 2025-04-09 | OS-CONNECT statewide network, ML + human vetting | V | — |
| MKT-15 | AccessMap on the App Store (US) | https://apps.apple.com/us/app/accessmap/id1123199015 | v2.2.2, 2021 | Exact name collision for "AccessMap"; app status | V | — |
| MKT-16 | iOSPointMapper (Taskar Center) | https://github.com/TaskarCenterAtUW/iOSPointMapper | n/s | iOS ML capture of OpenSidewalks data | V | — |
| MKT-17 | Providing accessibility information (VisitBritain) | https://www.visitbritain.org/business-advice/make-your-business-accessible-and-inclusive/providing-accessibility-information | n/s | AccessAble Detailed Access Guides, surveyors "do not judge access", prices from £165/£340 + VAT, 6 M+ users | V | Venue count unconfirmed |
| MKT-18 | AccessAble surveys at ELFT (NHS trust) | https://www.elft.nhs.uk/information-about-elft/equity-diversity/accessable-surveys-support-inclusivity-across-elft | reviewed 2026-10-12 | On-site measuring and photos | V | — |
| MKT-19 | Euan's Guide homepage | https://www.euansguide.com | news to 2026-11-19 | Charity; staff-checked reviews; first native app late Oct 2026 | V | — |
| MKT-20 | Euan's Guide on the App Store | https://apps.apple.com/us/app/euans-guide-disabled-access/id6812643586 | v1.0.1 | Reviewer-needs filters; privacy labels | V | — |
| MKT-21 | The state of accessibility: Access Survey results (Euan's Guide) | https://www.euansguide.com/news/access-survey-results-overview | 2026-03-12 | 2025 survey, 4,000+ respondents: 47 % find it hard to get access information before leaving home; 42 % avoid venues without it; 13 % feel confident visiting new places | V | Self-selected sample, UK |
| MKT-22 | The Euan's Guide Access Survey is now open | https://www.euansguide.com/news/access-survey-2025 | 2025-10-27 | 2024 survey, 6,000+ respondents: 77 % found venue websites misleading, confusing or inaccurate | V | Self-selected sample, UK |
| MKT-23 | Sociability interview (Pioneers Post) | https://www.pioneerspost.com/podcasts/20260331/sociability-the-accessibility-app-making-money-hospitality-venues-across-the-uk | 2026-03-31 | Personalisation, live crowd reports, AI turning photos into accessibility information | S | Founder interview |
| MKT-24 | Toyota Mobility Foundation press release | https://www.toyotamobilityfoundation.org/en/press-room/pressrelease05182026/ | 2026-05-18 | Sociability ~20,000 UK venues; routing pilot | V | Funder's release |
| MKT-25 | Sociability on the App Store (GB) | https://apps.apple.com/gb/app/sociability/id1460684620 | v4.2.63 | Live alerts; privacy labels | V | — |
| MKT-26 | Best Accessibility App in the UK (Sociability blog) | https://sociability.app/blog/best-accessibility-app-in-the-uk | 2026-04 | Sociability's own model claims | S | Self-published |
| MKT-27 | Apple previews innovative accessibility features (Apple Newsroom) | https://www.apple.com/newsroom/2022/05/apple-previews-innovative-accessibility-features/ | 2022-05-17 | Door Detection (on-device, LiDAR) | V | — |
| MKT-28 | Apple previews Live Speech, Personal Voice… (Apple Newsroom) | https://www.apple.com/newsroom/2023/05/apple-previews-live-speech-personal-voice-and-more-new-accessibility-features/ | 2023-05-16 | Point and Speak | V | Current LiDAR requirement unconfirmed |
| MKT-29 | Accessibility features (Apple) | https://www.apple.com/accessibility/features/ | n/s | Magnifier Detection Mode needs LiDAR | V | — |
| MKT-30 | Be My Eyes app page / Be My AI page | https://www.bemyeyes.com/bme-app/ ; https://www.bemyeyes.com/bme-ai/ | n/s | Scale, free; AI provider not disclosed | V | — |
| MKT-31 | Seeing AI; Seeing AI launches on Android (Microsoft) | https://www.seeingai.com ; https://blogs.microsoft.com/accessibility/seeing-ai-app-launches-on-android-including-new-and-updated-features-and-new-languages/ | 2023-12-04 | Free; generative descriptions | V | — |
| MKT-32 | Use Lookout to explore your surroundings (Google) | https://support.google.com/accessibility/android/answer/9031274 | n/s | Explore mode beta; privacy settings | V | — |
| MKT-33 | GoodMaps homepage; GoodMaps on the App Store | https://goodmaps.com ; https://apps.apple.com/be/app/goodmaps-indoor-navigation/id6444539843 | v2026.22.0 | Venue surveys, camera-based positioning, step-free routes, AR guidance | V | Marketing copy; pricing unconfirmed |
| MKT-34 | Matterport homepage | https://matterport.com | n/s | 3D digital twins | V | No accessibility claims; pricing page 404 |
| MKT-35 | ADA compliance (Digital Strada) | https://digitalstrada.com/solutions/ada-compliance | n/s | Matterport-based audits measuring doors, ramps, turning circles | V | Vendor claims |
| MKT-36 | Accessible indoor navigation software (Mappedin) | https://www.mappedin.com/resources/blog/accessible-indoor-navigation-software/ | updated 2026-03-13 | Step-free routing; pricing $0–165/map/month | V | Vendor |
| MKT-37 | Features (Moovit) | https://moovit.com/features/ | n/s | Wheelchair/stroller transit routes; 3,500 cities | V | Transit only |
| MKT-38 | Ginto needs profile; Ginto search (Ginto) | https://about.ginto.guide/en/features/needs-profile-app ; https://about.ginto.guide/en/features/search-app | updated 2026-10-18 | Objective data (cm) + per-profile grading; professional, owner and community sources; free app + paid Studio | V | — |
| MKT-39 | Ginto accessibility data (discover.swiss docs) | https://docs.discover.swiss/dev/concepts/ginto-accessibility-data/ | n/s | Profile list and 0–3 grades | V | — |
| MKT-40 | Wheel the World Series A (Wheel the World blog) | https://blog.wheeltheworld.com/wheel-the-world-series-a-accessible-travel/ | 2026-02-25 | "Accessibility Match" against 200+ data points; funding | V | Hotels only |
| MKT-41 | Vision Access AI | https://visionaccess.ai/en | n/s | Video-based AI accessibility reports, claimed measurements | V | Vendor; accuracy unproven |
| MKT-42 | ADA-Compliance-Scanner-iOS (GitHub) | https://github.com/sekkyoku/ADA-Compliance-Scanner-iOS- | n/s | Student ARKit + LiDAR + Gemini project, self-reported 92.2 % | V | Class project |
| MKT-43 | Su et al., RASSAR, CHI 2024 (DOI 10.1145/3613904.3642140) | https://jaewook-lee.com/files/papers/CHI2024_RASSAR.pdf | 2024 | Live AR on iPhone with LiDAR/RoomPlan/YOLO, 20 issue types, users confirm/delete; precision/recall 0.86/0.83 (researchers), 0.79/0.73 (participants); 3.5× faster than manual | V | Home-scale, not shared data |
| MKT-44 | RASSAR repository (Makeability Lab) | https://github.com/makeabilitylab/RASSAR | n/s | MIT licence; ARKit/RoomPlan | V | — |
| MKT-45 | Huang et al., Accessibility Scout (UIST 2025) | https://arxiv.org/abs/2507.23190 | 2025-07-31 | LLM-modelled personal needs scanning photos; 500 images, 10 users | V | Research prototype |
| MKT-46 | Su et al., CapNav | https://arxiv.org/abs/2602.18424 | 2026-02-20 | VLM indoor navigation benchmark across mobility profiles; performance drops with tighter constraints | V | Venue unconfirmed |
| MKT-47 | Kwon et al., AccessLens: Auto-detecting Inaccessibility of Everyday Objects (CHI 2024) | https://arxiv.org/abs/2401.15996 | v2 2024-02-23 | **Name collision**; 21 inaccessibility classes on everyday objects; AccessDB/AccessReal/AccessMeta/3A2; mAP 18.85 (own data), 14.86 (real photos) | V | Different problem (object add-ons) |
| MKT-48 | AccessLens dataset site; AccessLens-app repository | https://access-lens.web.app ; https://github.com/nahyunkwon/AccessLens-app | n/s | No licence shown on dataset or code | V | Size discrepancy vs paper |
| MKT-49 | accesslens.ca; danspelt/AccessLens (GitHub) | https://accesslens.ca ; https://github.com/danspelt/AccessLens | © 2026; repo archived 2026-10-21 | **Name collision**: live community accessibility map (Victoria, BC) with photos and 0–100 scores | V | — |
| MKT-50 | Other "AccessLens" repositories (GitHub) | https://github.com/anoushkawayangankar/AccessLens ; https://github.com/sunquickpapi/AccessLens | n/s; 2026 | Further name collisions (iOS barrier finder; hackathon walkway reporting) | V | — |
| MKT-51 | Search-only name hits: AccessLens for Confluence, AccessView datasheet, AccessDNA (genetics, acquired 2011), AccessChain (blockchain), Access Capture (enterprise packaging), AccessImpact | Search results only (atlassian.com, q80united.com, socaltech.com, play.google.com, accessitautomation.com, accessimpact.com) | various | Collision risk levels for module names | U | Not fetched; no trademark database searched |
| MKT-52 | accesschain (GitHub) | https://github.com/Devilwalkx/accesschain | n/s | Early London accessibility planner named AccessChain | V | — |
| MKT-53 | Darcy (2010), Tourism Management 31(6):816–826 | https://opus.lib.uts.edu.au/bitstream/10453/13991/1/2009001596.pdf | 2010 | Disability type and support needs predict information preferences; text + floor plan + photos preferred | V | Accommodation focus |
| MKT-54 | Li et al., Accessibility for Whom? (CHI 2025) | https://arxiv.org/abs/2502.19888 | 2025-02-27 | 190 users of canes, walkers, scooters, manual and powered wheelchairs rated 52 barrier images; perceptions vary by mobility aid | V | Online survey |
| MKT-55 | Chi, Sha & Zhang (W4A 2023, DOI 10.1145/3587281.3587292) | https://hilab.dev/research/VirtualTour/VirtualTourA11y.pdf | 2023 | 14 wheelchair users, Matterport tours; less mobile users need specific measurements; ADA labels "coarsely grained" | V | n = 14 |
| MKT-56 | Pei et al. (ASSETS 2023, DOI 10.1145/3597638.3608410) | https://hilab.dev/research/EmbodiedExploration/EmbodiedExploration.pdf | 2023 | Photos, video and 360° tours "often fall short" on individual details | V | n = 6 |
| MKT-57 | Zurich crowdsourcing study (ResearchGate 369548114) | https://www.researchgate.net/publication/369548114 | n/s | OSM barrier entries not found on site (11 of 26) | U | Not fetched |
| MKT-58 | Trakya University "Kampüs 4.0" (Anadolu Ajansı) | https://www.aa.com.tr/tr/yasam/trakya-universitesi-kampus-40-uygulamasi-engelli-ogrencilerin-islerini-kolaylastiriyor/3592724 | 2025-06-10 | Campus app with an accessible-areas map | S | News report |
| MKT-59 | kampus-erisilebilirlik-haritasi (GitHub, Selçuk University students) | https://github.com/kampus-erisilebilirlik/kampus-erisilebilirlik-haritasi | n/s | Student project comparing ramp slope/width with TS 9111; MIT | V | Not released |
| MKT-60 | BursaBüyükşehir Engelsiz Kulüp (App Store) | https://apps.apple.com/us/app/bursab%C3%BCy%C3%BCk%C5%9Fehir-engelsiz-kul%C3%BCp/id6447673655 | v1.1.5 | Municipal accessible-places map | V | — |
| MKT-61 | Susurluk Belediyesi Engelsiz Yaşam | https://engelsizyasam.susurluk.bel.tr | © 2024 | Rest-stop accessibility guide with feature filters | V | — |
| MKT-62 | Eriş360 (App Store) | https://apps.apple.com/sg/app/eri%C5%9F360/id6762749386 | v1.0.1 | Independent Turkish app with feature filters and ratings | V | — |
| MKT-63 | YÖK Engelsiz Üniversite Ödülleri Uygulama Usul ve Esasları | https://proje.yok.gov.tr/documentFiles/17539955324.Engelsiz%20%C3%9Cniversite%20%C3%96d%C3%BClleri%20Uygulama%20Usul%20ve%20Esaslar%C4%B1.pdf | n/s | Orange flag for physical accessibility; per-campus applications with 10–30 photos; possible on-site inspection; 3-year validity; direct award with TS 9111 certificate or the Ministry's accessibility certificate | V | — |
| MKT-64 | Turkish municipal news (Mudanya, Denizli, Mersin-Yenişehir, Malatya-Yeşilyurt, Konya, Ankara EGO, İBB) | Search results only | various | Municipal accessibility plans and maps | U | Not fetched; existence unconfirmed |
| MKT-65 | DeepWalk (Esri ArcNews) | https://www.esri.com/about/newsroom/arcnews/startup-partner-improves-sidewalk-accessibility-with-iphone-lidar-and-arcgis | n/s | iPhone LiDAR sidewalk audits | U | 403 |

## AI — Multimodal providers, reliability evidence, detection, prompt injection

| ID | Source (publisher) | URL | Date | Supports | St. | Limitations |
|---|---|---|---|---|---|---|
| AI-01 | Models (OpenAI) | https://developers.openai.com/api/docs/models | n/s | Current OpenAI model IDs (gpt-6-luna, gpt-6.1-terra, gpt-6.2-sol, gpt-6.2-astra) | V | Summariser |
| AI-02 | Pricing (OpenAI) | https://developers.openai.com/api/docs/pricing | n/s | Prices; +10 % regional endpoints; batch discount | V | Summariser; cross-checked with AI-03 |
| AI-03 | Model pages (OpenAI) | https://developers.openai.com/api/docs/models/gpt-6-luna | n/s | Specs, reasoning effort, rate limits | V | Summariser |
| AI-04 | Images and vision (OpenAI) | https://developers.openai.com/api/docs/guides/images-vision | n/s | 32-px patch token formula; models "struggle with tasks requiring precise spatial localization" | V | 6.x models missing from multiplier table |
| AI-05 | Structured model outputs (OpenAI) | https://developers.openai.com/api/docs/guides/structured-outputs | n/s | Strict JSON Schema subset and limits | V | — |
| AI-06 | Rate limits (OpenAI) | https://developers.openai.com/api/docs/guides/rate-limits | n/s | Usage tiers | V | Summariser |
| AI-07 | Your data (OpenAI) | https://developers.openai.com/api/docs/guides/your-data | n/s | No training by default; abuse logs up to 30 days; ZDR for approved customers | V | Summariser |
| AI-08 | Data residency (OpenAI) | https://developers.openai.com/api/docs/guides/data-residency | n/s | Europe region with in-region inference | V | Eligibility unclear |
| AI-09 | Supported countries (OpenAI) | https://developers.openai.com/api/docs/supported-countries | n/s | Turkey listed | V | Summariser |
| AI-10 | Safety in building agents (OpenAI) | https://developers.openai.com/api/docs/guides/agent-builder-safety | n/s | Prompt-injection guidance: untrusted input out of developer messages, enums and schemas | V | Summariser |
| AI-11 | Gemini models (Google) | https://aistudio.google.com/docs/models | n/s | Model IDs (gemini-4-hydrogen, gemini-4-carbon, gemini-3.5-flash-lite, gemini-3.1-flash-lite); deprecations | V | — |
| AI-12 | Gemini model pages (Google) | https://aistudio.google.com/docs/models/gemini-4-hydrogen | updated 2026-11 | Capabilities, thinking levels | V | Summariser |
| AI-13 | Gemini Developer API pricing (Google) | https://aistudio.google.com/docs/pricing | n/s | Hydrogen $1.50/$7.50; 3.5 Flash-Lite $0.30/$2.50; 3.1 Flash-Lite $0.25/$1.50 per 1 M tokens; free tier "used to improve our products: Yes", paid "No" | V | Spot-checked by the lead author; page contained embedded injection text (ignored) |
| AI-14 | Image understanding (Google) | https://aistudio.google.com/docs/image-understanding | n/s | Box coordinates "scale to [0, 1000]", order [y0, x0, y1, x1]; examples use `gemini-4-hydrogen`; models trained for detection/segmentation | V | Spot-checked by the lead author; segmentation description inconsistent |
| AI-15 | Media resolution (Google) | https://aistudio.google.com/docs/media-resolution | n/s | Per-image token caps (default ~1,120) | V | Counts approximate |
| AI-16 | Structured output (Google) | https://aistudio.google.com/docs/structured-output | n/s | Supported and silently stripped schema keywords | V | Summariser |
| AI-17 | Gemini API Additional Terms (Google) | https://aistudio.google.com/docs/terms | effective 2026-03-23 | Free vs paid data use; paid tier required when serving EEA/CH/UK users; age 18+ | V | Summariser |
| AI-18 | Data logs and sharing (Google) | https://aistudio.google.com/docs/logs-policy | n/s | Project logging on by default (newer projects), 55-day default | V | — |
| AI-19 | Abuse monitoring (Google) | https://aistudio.google.com/docs/usage-policies.md | n/s | 55-day retention for abuse monitoring | V | — |
| AI-20 | Rate limits; Billing (Google) | https://aistudio.google.com/docs/rate-limits ; https://aistudio.google.com/docs/billing | n/s | Tier 1 needs linked billing and $5 prepay; $250/month cap | V | Per-model limits only in AI Studio |
| AI-21 | Available regions (Google) | https://aistudio.google.com/docs/available-regions | n/s | Türkiye listed | V | Summariser |
| AI-22 | Vertex AI (Agent Platform) pricing (Google Cloud) | https://cloud.google.com/vertex-ai/generative-ai/pricing | n/s | Same prices on global endpoint; +10 % non-global | V | — |
| AI-23 | Vertex AI zero data retention (Google Cloud) | https://docs.cloud.google.com/vertex-ai/generative-ai/docs/vertex-ai-zero-data-retention | n/s | ZDR controls | V | Summariser |
| AI-24 | Vertex AI data residency; locations (Google Cloud) | https://docs.cloud.google.com/vertex-ai/generative-ai/docs/learn/data-residency | n/s | `eu` multi-region endpoint; no Türkiye region | V | Availability ticks lost in extraction |
| AI-25 | Currencies for Cloud Billing (Google Cloud) | https://docs.cloud.google.com/billing/docs/resources/currency | n/s | Turkey billed in TRY by card | V | Summariser |
| AI-26 | Models overview (Anthropic) | https://platform.claude.com/docs/en/about-claude/models/overview | n/s | Claude model IDs and relative latency labels | V | Cross-checked with the Claude API reference available to the lead author |
| AI-27 | Pricing (Anthropic) | https://platform.claude.com/docs/en/about-claude/pricing | n/s | Haiku 5.5 $0.10/$0.50; Sonnet 5.5 $2/$10; Opus 5.5 $4/$20; Fable 5.2 $8/$40 per 1 M tokens; `inference_geo` multiplier | V | — |
| AI-28 | Vision (Anthropic) | https://platform.claude.com/docs/en/build-with-claude/vision | n/s | Token formula ⌈w/28⌉×⌈h/28⌉; limitations | V | — |
| AI-29 | Coordinates and bounding boxes (Anthropic) | https://platform.claude.com/docs/en/build-with-claude/vision-coordinates | n/s | Absolute pixel coordinates work best; normalised 0–1000 does not work well; `transformations.oversized_image: "error"` | V | Spot-checked by the lead author |
| AI-30 | Structured outputs (Anthropic) | https://platform.claude.com/docs/en/build-with-claude/structured-outputs | n/s | Grammar-constrained output; no numeric bounds or `maxItems` | V | — |
| AI-31 | Rate limits (Anthropic) | https://platform.claude.com/docs/en/api/rate-limits | n/s | Usage tiers | V | — |
| AI-32 | API and data retention; data residency (Anthropic) | https://platform.claude.com/docs/en/manage-claude/api-and-data-retention ; https://platform.claude.com/docs/en/manage-claude/data-residency | n/s | No training on API data; ZDR via sales (not for Fable/Mythos); inference geo `us`/`global` only | V | — |
| AI-33 | How long do you store my organization's data? (Anthropic Privacy Center) | https://privacy.claude.com/en/articles/7996866-how-long-do-you-store-my-organization-s-data | 2026-07-01 | Deletion within 30 days | V | Summariser |
| AI-34 | Supported Regions Policy (Anthropic) | https://www.anthropic.com/supported-countries | effective 2026-11-12 | Türkiye listed | V | Summariser |
| AI-35 | Mitigate jailbreaks and prompt injections (Anthropic) | https://platform.claude.com/docs/en/test-and-evaluate/strengthen-guardrails/mitigate-jailbreaks | n/s | Treat image text as untrusted; red-team | V | — |
| AI-36 | LLM01:2025 Prompt Injection (OWASP) | https://genai.owasp.org/llmrisk/llm01-prompt-injection/ | 2025 | Multimodal injection; constrain outputs, validate deterministically, least privilege, human approval | V | Summariser |
| AI-37 | Mitigating prompt injection attacks with a layered defense strategy (Google) | https://blog.google/security/mitigating-prompt-injection-attacks/ | 2025-06-13 | Layered defences | V | Blog |
| AI-38 | O'Meara et al., RampNet (arXiv 2508.09415); RampNet repo and model card | https://arxiv.org/abs/2508.09415 ; https://github.com/ProjectSidewalk/RampNet | 2025-08-13 | Curb-ramp detection AP 0.9205 after erratum (P 0.949, R 0.873); MIT; panorama input | V | Specialist model, panoramas only |
| AI-39 | sidewalk-validator-ai (Project Sidewalk) | https://github.com/ProjectSidewalk/sidewalk-validator-ai | round 2026-10 | DINOv2-L validator AUCs (curb ramp 0.953 … surface problem 0.855); open VLMs near chance on obstacles | V | Not peer-reviewed |
| AI-40 | Lieu et al., Can VLMs Reliably Assess Sidewalk Accessibility Attributes… (arXiv 2609.17882) | https://arxiv.org/abs/2609.17882 | 2026-09-15 | Calibrated VLM errors ≈ ±1.0 m width, ±3.6–5.0° slope; "self-consistency is not evidence of accuracy" | V | Preprint; one city |
| AI-41 | Robicheaux et al., Roboflow100-VL (arXiv 2505.20612) | https://arxiv.org/abs/2505.20612 | v4 2025-10-22 | Zero-shot mAP: GroundingDINO 15.7, OWLv2 13.6, Gemini 2.5 Pro 11.6 | V | Older Gemini |
| AI-42 | Zhou et al., LVLMs for 2D object detection under SOTIF (arXiv 2601.22830) | https://arxiv.org/abs/2601.22830 | v2 2026-07-14 | Gemini 3 best VLM; looser boxes than specialist detectors | V | Traffic domain |
| AI-43 | Shan et al., EPIC-Bench (arXiv 2605.17070) | https://arxiv.org/abs/2605.17070 | 2026-05-16 | Embodied grounding: Gemini-3-Pro 54.81, GPT-5.5 50.16, Claude Sonnet 4.6 43.24 | V | Preprint |
| AI-44 | Fu et al., BLINK (ECCV 2024) | https://arxiv.org/abs/2404.12390 | 2024 | Perception gap vs humans (older models) | V | Old models |
| AI-45 | Samarakoon et al., Hijacking Robots with a Piece of Paper (arXiv 2608.05715) | https://arxiv.org/abs/2608.05715 | 2026-08-06 | Printed-text injection succeeded in 27–29 % of trials; masking text stopped all | V | Robot setting; preprint |
| AI-46 | Li et al., AgentTypo (arXiv 2510.04257) | https://arxiv.org/abs/2510.04257 | v2 2026-11-02 | Typographic injections 45–83 % success on web agents | V | Web agents |
| AI-47 | Open Images V7 facts and boxable classes (Google) | https://storage.googleapis.com/openimages/web/factsfigures_v7.html | n/s | Stairs, Door, Door handle, Bench, Wheelchair, Toilet; no Ramp/Handrail/Curb/Elevator; annotations CC BY 4.0 | V | Image licences "listed as" CC BY 2.0 without warranty |
| AI-48 | COCO terms and classes | https://cocodataset.org/dataset/termsofuse.htm | n/s | Only bench (and chair, toilet) relevant | V | Class list via third party |
| AI-49 | ADE20K class list (CSAILVision); licence summary (Ultralytics) | https://raw.githubusercontent.com/CSAILVision/sceneparsing/master/objectInfo150.csv | n/s | Stairs, step, door, railing, bannister, escalator, bench; images non-commercial | V/S | Official terms site unreachable |
| AI-50 | Mapillary Vistas (Dataset Ninja) | https://datasetninja.com/mapillary-vistas-dataset | n/s | Curb, curb cut, sidewalk; CC BY-NC-SA 4.0 | S | Secondary |
| AI-51 | Stolberg, Image Dataset of Accessibility Barriers (Zenodo) | https://zenodo.org/record/6382090 | 2022-03-24 | CC BY 4.0; 5,538 images: steps, stairs, ramps (143), grab bars | V | Few ramps; no doors or elevators |
| AI-52 | Roboflow Universe stairs datasets | https://universe.roboflow.com/vasile-grosu-uslqx/stairs-ramps | n/s | Small datasets, mixed licences | S | 403; snippets |
| AI-53 | License (Ultralytics); YOLO-World docs | https://www.ultralytics.com/license ; https://docs.ultralytics.com/models/yolo-world/ | n/s | AGPL-3.0 or Enterprise licence; trained models AGPL by default | V | Silent on exported formats |
| AI-54 | YOLO-World repository (Tencent AILab) | https://github.com/AILab-CVC/YOLO-World | n/s | GPL-3.0 | V | — |
| AI-55 | OWLv2, Grounding DINO, Florence-2 model cards/repos | https://huggingface.co/google/owlv2-base-patch16-ensemble ; https://github.com/IDEA-Research/GroundingDINO ; https://huggingface.co/microsoft/Florence-2-large | n/s | Apache-2.0 / Apache-2.0 / MIT | V | No iPhone Core ML benchmarks found |
| AI-56 | Aoki et al., Ref-YOLO-World (arXiv 2611.27756) | https://arxiv.org/abs/2611.27756 | 2026-11-20 | Core ML open-vocabulary detector at 15.73 FPS on iPhone 15 Pro | V | Referring-expression task |
| AI-57 | RF-DETR repository (Roboflow) | https://github.com/roboflow/rf-detr | n/s | Apache-2.0 sizes; Nano 48.4 AP COCO | V | Core ML export undocumented |
| AI-58 | Building an object detector data source (Apple Create ML) | https://developer.apple.com/documentation/createml/building-an-object-detector-data-source | n/s | Create ML detector training input | V | — |

## PAN — Panoramas, tours, 3D, indoor standards, persistent anchors

| ID | Source (publisher) | URL | Date | Supports | St. | Limitations |
|---|---|---|---|---|---|---|
| PAN-01 | iPhone 13 Tech Specs (Apple) | https://support.apple.com/en-us/111872 | n/s | Pano up to 63 MP; Ultra Wide 120° FOV; A15; no LiDAR listed | V | — |
| PAN-02 | API for taking panorama & stitching (Apple Developer Forums) | https://developer.apple.com/forums/thread/741244 | 2023-11 | "There is no API in AVFoundation for capturing panoramas" (Apple DTS) | V | Forum answer |
| PAN-03 | Apple iOS 6 Panorama mode (PhotoSecrets) | https://www.photosecrets.com/apple-ios-6-panorama-mode | 2012 | Pano sweep up to 240° | S | Search excerpt |
| PAN-04 | Teleport: 360° Camera (App Store) | https://apps.apple.com/us/app/teleport-360-camera/id6476905405 | v3.5.2 | Spherical panoramas from 16 shots; Street View upload; face blur on publish | V | Output format and resolution unpublished |
| PAN-05 | Google shutting down Street View app (9to5Google) | https://9to5google.com/2022/11/01/google-street-view-app-shutting-down/ | 2022-11-01 | Standalone Street View app closed March 2023 | S | Date inconsistency (21/31 March) |
| PAN-06 | Create & publish Photo Spheres (Google Maps Help) | https://support.google.com/maps/answer/7012050 | n/s | Indoor photo spheres: ≥ 7.5 MP, 2:1, ≤ 75 MB, ~1 m spacing, ≤ 100 photos | V | Page truncated |
| PAN-07 | Upload 360 videos to Street View Studio (Google Maps Help) | https://support.google.com/maps/answer/7546470 | n/s | "Only outdoor videos can be converted into Street View" | V | — |
| PAN-08 | Street View Publish API reference and limits (Google) | https://developers.google.com/streetview/publish/reference/rest | n/s | Free; pose/level/places/connections; OAuth; XMP required | V | Acceptance criteria page did not load |
| PAN-09 | Photo Sphere XMP Metadata (Google) | https://developers.google.com/streetview/spherical-metadata | n/s | GPano fields; equirectangular only; heading refers to image centre | V | — |
| PAN-10 | Insta360 X5 product page; launch coverage (Android Authority) | https://www.insta360.com/product/insta360-x5 ; https://www.androidauthority.com/insta360-x5-launched-3546854/ | 2025-04 | 72 MP 11904×5952 stills; US$549.99 at launch | S | 403 / excerpts |
| PAN-11 | Insta360 X6 launch (Android Authority) | https://www.androidauthority.com/insta360-x6-camera-launched-3697702/ | 2026-08 | Up to 120 MP; US$699.99 | S | Excerpt |
| PAN-12 | Insta360 online manual (file formats, XMP) | https://onlinemanual.insta360.com/x5/en-us/operating-tutorials/storage/fileformat | n/s | In-camera stitching to JPG with equirectangular XMP; INSP/DNG export via app/Studio | V | — |
| PAN-13 | Insta360 SDK guide; iOS-SDK repo | https://onlinemanual.insta360.com/developer/en-us/resource/sdk ; https://github.com/Insta360Develop/iOS-SDK | n/s | SDK on application; Wi-Fi required; iOS repo no longer maintained | V | Licence not shown |
| PAN-14 | RICOH THETA X user guide; THETA API specs | https://theta-archive.ricoh360.com/support.theta360.com/en/manual/x/content/add_info/add_info_01.html ; https://github.com/ricohapi/theta-api-specs | n/s | 11008×5504 JPEG; HTTP/OSC Web API | V | Price unconfirmed |
| PAN-15 | RealityKit documentation: RealityView, RealityViewCamera, RealityViewCameraContent (Apple) | https://developer.apple.com/documentation/realitykit/realityview | n/s | `RealityView` iOS 18+; non-AR mode with `.virtual` camera; projection, ray and hit-testing | V | Fixed-point look-around controls not confirmed |
| PAN-16 | RealityKit documentation: UnlitMaterial, TextureResource, ARView.CameraMode.nonAR, PerspectiveCameraComponent (Apple) | https://developer.apple.com/documentation/realitykit/unlitmaterial | n/s | Inside-out sphere building blocks; pre-iOS 18 fallback | V | — |
| PAN-17 | SceneKit documentation (Apple) | https://developer.apple.com/documentation/scenekit | n/s | "SceneKit is deprecated, use RealityKit instead" (26.0) | V | — |
| PAN-18 | Bring your SceneKit projects to RealityKit (WWDC25 session 288) | https://developer.apple.com/videos/play/wwdc2025/288/ | 2025 | Soft deprecation; maintenance mode; not recommended for new apps | V | — |
| PAN-19 | CTPanoramaView, SwiftUIPanoramaViewer, Fisheye, MetalScope (GitHub) | https://github.com/scihant/CTPanoramaView ; https://github.com/Appracatappra/SwiftUIPanoramaViewer | pushed 2024-08 / 2026-06 | MIT SceneKit viewers without hotspot support | V | — |
| PAN-20 | Metal Feature Set Tables (Apple) | https://developer.apple.com/metal/Metal-Feature-Set-Tables.pdf | 2026-10-23 | A15 = Apple8; max 2D texture 16,384 px (Apple3–9) | V | — |
| PAN-21 | Core Motion: NSMotionUsageDescription, CMMotionManager, `authorizationStatus` (Apple) | https://developer.apple.com/documentation/coremotion/cmmotionmanager | n/s | One motion manager; `CMMotionManager.authorizationStatus` new in iOS 27.2 | V | Prompting behaviour in 27.2 unconfirmed |
| PAN-22 | Pannellum reference; repository | https://pannellum.org/documentation/reference/ ; https://github.com/mpetroff/pannellum | pushed 2026-11-07 | Tour JSON (scenes, hotSpots, yaw/pitch, northOffset, partial panoramas); MIT | V | — |
| PAN-23 | Marzipano | https://github.com/google/marzipano | archived 2023-10 | Archived; avoid | V | — |
| PAN-24 | Photo Sphere Viewer VirtualTour plugin | https://photo-sphere-viewer.js.org/plugins/virtual-tour.html | pushed 2026-11-26 | Node/link data model (yaw/pitch or texture coordinates, GPS) | V | — |
| PAN-25 | Matterport (App Store); SDK for Embeds; Matterport for All (blog) | https://apps.apple.com/us/app/matterport/id701086043 ; https://matterport.github.io/showcase-sdk/sdk_home.html ; https://matterport.com/blog/matterport-for-all-and-our-mission-to-make-every-space-more-valuable-and | 2024-08-01 (blog) | Phone/360/Pro capture; web-only SDK; viewer accessibility, not space accessibility | V | Pricing figures conflict (third parties) |
| PAN-26 | CloudPano pricing (Help Center) | https://help.cloudpano.com/en/articles/5757713-what-is-the-cost-for-cloudpano | 2026-03-10 | Pro $27/month; Street View publish $9.99 each | V | — |
| PAN-27 | RoomPlan documentation; WWDC22 session 10127 (Apple) | https://developer.apple.com/documentation/roomplan ; https://developer.apple.com/videos/play/wwdc2022/10127/ | 2022 | LiDAR only; walls/doors/windows/openings + 16 object categories incl. stairs, toilet; USD export; best ≤ 9×9 m, ≥ 50 lux, < 5 min | V | No accuracy figures; no ramp/elevator/grab-bar categories |
| PAN-28 | Object Capture area mode (WWDC24 session 10107) | https://developer.apple.com/videos/play/wwdc2024/10107/ | 2024 | On-device guided capture on iPhone 12 Pro and later models; Mac processing | V | — |
| PAN-29 | Scaniverse (App Store); Niantic Spatial pricing | https://apps.apple.com/us/app/scaniverse-3d-scanner/id1541433223 ; https://www.nianticspatial.com/pricing | v5.2.9; ©2026 | On-device splats, LiDAR optional; SPZ/PLY/USDZ export; commercial rights only on Pro/Enterprise | V | — |
| PAN-30 | Polycam pricing | https://poly.cam/pricing | n/s | Splats from Basic plan | V | — |
| PAN-31 | GaussianSplatResource / GaussianSplatComponent (RealityKit 27); WWDC26 session 279 | https://developer.apple.com/videos/play/wwdc2026/279/ | 2026 | Native splat rendering iOS 27+, Apple7+ GPU; app parses files itself | V | Splat limit unpublished |
| PAN-32 | iOS 27 (Apple) | https://www.apple.com/ios/ | n/s | iPhone 13 supported by iOS 27 | V | — |
| PAN-33 | MetalSplatter; SPZ (GitHub) | https://github.com/scier/MetalSplatter ; https://github.com/nianticlabs/spz | pushed 2026-09 | MIT splat renderer and format | V | — |
| PAN-34 | glTF Gaussian splatting (Khronos press release) | https://www.khronos.org/news/press/gltf-gaussian-splatting-press-release | 2026-02-03 | `KHR_gaussian_splatting` release candidate | V | Ratification reported by third party only |
| PAN-35 | IMDF 1.0.0 (OGC Community Standard 20-094) | https://docs.ogc.org/cs/20-094/index.html | 2021-02-18 | Relationship categories (elevator, escalator, ramp, stairs, traversal); unit categories; accessibility values | V | — |
| PAN-36 | OpenSidewalks Schema v0.3 | https://github.com/OpenSidewalks/OpenSidewalks-Schema | 2026-01-27 | Node/edge/zone graph; incline, width, surface, step_count, kerb, tactile_paving | V | Licence not asserted |
| PAN-37 | Simple Indoor Tagging (OSM Wiki) | https://wiki.openstreetmap.org/wiki/Simple_Indoor_Tagging | edited 2026-07-27 | level, indoor=*, stairs, elevators | V | No ramps or `wheelchair=*` |
| PAN-38 | GTFS Schedule Reference | https://gtfs.org/documentation/schedule/reference/ | n/s | `pathways.txt` modes and fields (is_bidirectional, length, traversal_time, stair_count, max_slope, min_width); `wheelchair_boarding`; `levels.level_index` | V | — |
| PAN-39 | IndoorGML (OGC) | https://www.ogc.org/standards/indoorgml/ | 1.1: 2020-11-05 | Node-relation graph of indoor cells | V | 2.0 not fully read |
| PAN-40 | ARWorldMap; Saving and loading world data (Apple) | https://developer.apple.com/documentation/arkit/arworldmap | n/s | Shareable; relocalises only in the same environment | V | Robustness to change undocumented |
| PAN-41 | ARCore Geospatial API (iOS) and VPS availability (Google) | https://developers.google.com/ar/develop/geospatial | n/s | Street View-based VPS; indoors relies on VPS coverage; quotas | V | Price, Türkiye venue coverage unknown |
| PAN-42 | ARCore Cloud Anchors (iOS) | https://developers.google.com/ar/develop/ios/cloud-anchors/overview | n/s | Cross-platform room-scale anchors; 24 h with API key | V | Max lifetime unknown |
| PAN-43 | Niantic Spatial Localize | https://www.nianticspatial.com/products/localize | n/s | Indoor/outdoor VPS with private maps; tested 0.5 m / 0.5°; credit pricing | V | Docs page contained instructions aimed at AI agents (ignored) |

## PRV — Privacy, data protection, trust and safety, regulation

| ID | Source (publisher) | URL | Date | Supports | St. | Limitations |
|---|---|---|---|---|---|---|
| PRV-01 | Law No. 6698 on the Protection of Personal Data, consolidated (mevzuat.gov.tr) | https://www.mevzuat.gov.tr/MevzuatMetin/1.5.6698.pdf | RG 2016-04-07; consolidated incl. Law 7499 | Arts. 3, 6 (special categories incl. health), 9 (transfers), 10, 12, 13, 16, 17, 18, 28 | V | — |
| PRV-02 | Law No. 7499 (Resmî Gazete) | https://www.resmigazete.gov.tr/eskiler/2024/03/20240312-1.htm | 2024-03-12 | Amendments to KVKK Arts. 6, 9, 18; in force 2024-06-01 | V | Characters partly garbled |
| PRV-03 | Regulation on transfers of personal data abroad (Resmî Gazete No. 32598) | https://www.resmigazete.gov.tr/eskiler/2024/07/20240710-2.htm | 2024-07-10 | Standard contract use and 5-business-day notification; "occasional" transfers | V | — |
| PRV-04 | KVKK announcement on standard contracts | https://www.kvkk.gov.tr/Icerik/8170 | 2025-02-05 | Signing and notification formalities | V | — |
| PRV-05 | KVKK: Özel Nitelikli Kişisel Veriler | https://www.kvkk.gov.tr/Icerik/2051 | 2018-01-31 | Exhaustive list; adequate-measures Decision 2018/10 | V | — |
| PRV-06 | KVKK Special Categories Guide (Publication No. 51) | https://www.kvkk.gov.tr/SharedFolderServer/CMSFiles/70f95c73-06a2-44dc-81e9-34201bdd7f5c.pdf | 2025-02 | Health data = any information on physical and mental health; photos biometric only when processed for unique identification | V | Disability/mobility not named explicitly |
| PRV-07 | KVKK Principle Decision 2026/347 | https://www.kvkk.gov.tr/Icerik/8710 | 2026-03-24 | Notice and consent as separate texts; acknowledge, never "approve" the notice | V | — |
| PRV-08 | KVKK decision summary 2024/1361 | https://www.kvkk.gov.tr/Icerik/8884/2024-1361 | published 2026-08-10 | Bundled consent invalid; consent not a precondition of service; app cookies opt-in; toilet-camera ban quoted | V | — |
| PRV-09 | KVKK decision summary 2021/422 | https://www.kvkk.gov.tr/Icerik/7110/2021-422 | n/s | Posting photos without a legal basis unlawful | V | — |
| PRV-10 | KVKK announcement on VERBİS Decisions 2025/1572 and 2025/2393 | https://www.kvkk.gov.tr/Icerik/8577 | 2026-01-12 | VERBİS exemption thresholds | V | Foreign-controller point from a snippet |
| PRV-11 | KVKK data breach notification | https://www.kvkk.gov.tr/Icerik/7627 | 2023-06-19 | Decision 2019/10: notify the Board within 72 hours | V | — |
| PRV-12 | KVKK generative-AI guide (Anadolu Ajansı report) | https://www.aa.com.tr/tr/bilim-teknoloji/kvkk-15-soruda-uretken-yapay-zeka-ve-kisisel-verilerin-korunmasi-rehberi-hazirladi/3752568 | 2025-11-24 | Impact assessments; privacy by design | S | Guide itself not read |
| PRV-13 | GDPR, Regulation (EU) 2016/679 as adopted (legislation.gov.uk) | https://www.legislation.gov.uk/eur/2016/679/contents/adopted | OJ text | Arts. 4(15), 5, 6, 7, 9, 17, 25, 33, 35; Recital 35 (disability), Recital 51 (photos) | V | EUR-Lex blocked; OJ reproduction used |
| PRV-14 | WP29 DPIA Guidelines WP248 rev.01 | https://ec.europa.eu/newsroom/article29/redirection/document/47711 | 2017-10-04 | Nine DPIA criteria | V | — |
| PRV-15 | EDPB Guidelines 3/2019 on video devices v2.0 | https://www.edpb.europa.eu/sites/default/files/files/file1/edpb_guidelines_201903_video_devices_en_0.pdf | 2020-01-29 | Household exemption construed narrowly | V | — |
| PRV-16 | EDPB Guidelines 05/2021 v2.0 | https://www.edpb.europa.eu/system/files/2023-02/edpb_guidelines_05-2021_interplay_between_the_application_of_art3-chapter_v_of_the_gdpr_v2_en_0.pdf | 2023-02-14 | What counts as a transfer | V | — |
| PRV-17 | CURIA press release 106/25 (Latombe) | https://curia.europa.eu/site/upload/docs/application/pdf/2025-09/cp250106en.pdf | 2025-09-03 | General Court dismissed the DPF challenge | V | — |
| PRV-18 | DPF appeal commentary (WilmerHale; IAPP) | https://www.wilmerhale.com/en/insights/blogs/wilmerhale-privacy-and-cybersecurity-law/20251201-european-court-of-justice-to-review-challenge-to-eu-us-data-privacy-framework | 2025-12-01; 2026-11 | Appeal C-703/25 P pending | S | Secondary |
| PRV-19 | EDPB letter on Trump v. Slaughter | https://www.edpb.europa.eu/system/files/2026-08/edpb_letter_20260731_us_supremecourt_judgment_trump_v_slaughter_en.pdf | 2026-07-31 | EDPB asked the Commission to assess impact on the DPF | V | — |
| PRV-20 | OpenAI Data Processing Addendum | https://openai.com/policies/data-processing-addendum/ | updated 2025-12-01 | Processor terms, SCCs; no Türkiye terms | V | — |
| PRV-21 | Gemini API Additional Terms (Google) | https://aistudio.google.com/docs/terms | effective 2026-03-23 | Do not submit personal information to unpaid services; paid tier processor terms; no clinical/medical-advice use | V | — |
| PRV-22 | Anthropic Data Processing Addendum | https://www.anthropic.com/legal/data-processing-addendum | effective 2025-02-24 | Processor; SCCs; 48-hour breach notice | V | Retention statements differ between two Anthropic pages (see AI-32, AI-33) |
| PRV-23 | Apple documentation: Vision face detection; ImageIO metadata options; AVCapturePhoto | https://developer.apple.com/documentation/vision/vndetectfacerectanglesrequest | n/s | On-device face boxes; `kCGImageMetadataShouldExcludeGPS` does not filter MakerNote/XMP location | V | No accuracy figures |
| PRV-24 | sharp output API | https://sharp.pixelplumbing.com/api-output | release v0.35.5, 2026-09-27 | All metadata removed by default; call `rotate()` to keep orientation | V | — |
| PRV-25 | Redaction tool licences (GitHub API metadata) | https://github.com/ankandrew/fast-alpr ; https://github.com/ankandrew/open-image-models ; https://github.com/ORB-HD/deface ; https://github.com/facebookresearch/EgoBlur | as accessed | fast-alpr MIT; open-image-models MIT; deface MIT; EgoBlur code Apache-2.0 (+ model licence); OpenALPR AGPL-3.0 | V | Weights and training data provenance not checked |
| PRV-26 | OSM Wiki: Vandalism | https://wiki.openstreetmap.org/wiki/Vandalism | n/s | Revert and blocking process | V | — |
| PRV-27 | Wheelmap FAQ | https://news.wheelmap.org/en/faq/ | n/s | Photo rules; report image | S | 403; snippet |
| PRV-28 | Saha et al., Project Sidewalk (CHI 2019, DOI 10.1145/3290605.3300292) | https://makeabilitylab.cs.washington.edu/media/publications/Saha_ProjectSidewalkAWebBasedCrowdsourcingToolForCollectingSidewalkAccessibilityDataAtScale_CHI2019.pdf | 2019 | Recall 68/61/49 %, precision ≈ 70 %; majority vote 87.4 % precision; "no curb ramp" (absence) precision 20.5 % | V | — |
| PRV-29 | Hara, Le, Froehlich (CHI 2013) | https://makeabilitylab.cs.washington.edu/media/publications/Hara_CombiningCrowdsourcingAndGoogleStreetViewToIdentifyStreetLevelAccessibilityProblems_CHI2013.pdf | 2013 | 81 % accuracy, 93 % with quality control | V | — |
| PRV-30 | Google blog: fighting fake reviews with AI | https://blog.google/products-and-platforms/products/maps/google-business-profiles-ai-fake-reviews/ | 2024 data | Moderation volumes | V | — |
| PRV-31 | App Store Review Guidelines (Apple) | https://developer.apple.com/app-store/review/guidelines/ | 2026-10-16 | 1.2 UGC (filtering, reporting, blocking, contact); 1.4.1; 5.1.1(v) account deletion; 5.1.2(i) third-party AI disclosure and explicit permission; 5.1.3(ii) no personal health information in iCloud | V | — |
| PRV-32 | App privacy details (Apple) | https://developer.apple.com/app-store/app-privacy-details/ | n/s | "Health" privacy-label category | V | — |
| PRV-33 | Detect doors, people and furniture around you (iPhone User Guide) | https://support.apple.com/guide/iphone/detect-doors-people-and-furniture-around-you-iph35c335575/ios | iOS 27 | Disclaimer: not for high-risk or emergency situations or for navigation | V | — |
| PRV-34 | Be My Eyes Terms of Service | https://www.bemyeyes.com/terms-of-service/ | effective 2026-02-12 | Not a mobility aid; AI can hallucinate; not for safety-critical decisions | V | — |
| PRV-35 | EU MDR 2017/745, Art. 2 (as adopted) | https://www.legislation.gov.uk/eur/2017/745/article/2/adopted | OJ text | Medical purpose includes compensation for disability; intended purpose from labelling and promotion | V | MDCG 2019-11 not read |
| PRV-36 | FDA Policy for Device Software Functions and Mobile Medical Applications | https://www.fda.gov/media/80958/download | 2022-09-28 | Intended use; generic aids are not devices | V | — |
| PRV-37 | European Accessibility Act, Directive 2019/882 (as adopted); Commission EAA page | https://www.legislation.gov.uk/eudr/2019/882/contents/adopted | OJ text | Scope (consumer services incl. e-commerce), microenterprise exemption | V | — |
| PRV-38 | ETSI EN 301 549 V4.1.1 | https://www.etsi.org/deliver/etsi_en/301500_301599/301549/04.01.01_60/en_301549v040101p.pdf | 2026-09 | Harmonised standard mapping WCAG 2.2 | V | OJ citation not checked |
| PRV-39 | WCAG 2.2; WCAG2ICT; WCAG2Mobile (W3C) | https://www.w3.org/TR/WCAG22/ ; https://www.w3.org/TR/wcag2ict-22/ ; https://www.w3.org/TR/wcag2mobile-22/ | 2024-12-12; 2025-12-11; 2025-05-06 | Status of the accessibility guidelines for the app itself | V | WCAG2Mobile is a draft note |
| PRV-40 | Turkish Penal Code No. 5237; Civil Code No. 4721; Law No. 5846; Law No. 5651 (mevzuat.gov.tr) | https://www.mevzuat.gov.tr/anasayfa/MevzuatFihristDetayIframe?MevzuatTur=1&MevzuatNo=5237&MevzuatTertip=5 | consolidated | TCK 116(2), 134–138; TMK Art. 24; FSEK Art. 86 (pictures of persons); Law 5651 Arts. 5, 9/A | V | Questions for counsel, not conclusions |

## APL — Apple platform (Apple documentation unless noted; developer docs read via their JSON endpoints)

| ID | Source | URL | Date | Supports | St. | Limitations |
|---|---|---|---|---|---|---|
| APL-01 | SDK and system requirements | https://developer.apple.com/xcode/system-requirements/ | n/s | Xcode/macOS/Swift ranges; Xcode 26.x device support iOS 15+ | V | Lists 26.4.1, not 26.4 |
| APL-02 | Xcode 27 Release Notes | https://developer.apple.com/documentation/xcode-release-notes/xcode-27-release-notes | n/s | Swift 6.4; macOS 26.6+; Apple silicon; iOS 17+ debugging; ASan known issue with Xcode ≤ 26.4 on iOS 27 | V | — |
| APL-03 | Releases (Apple Developer News) | https://developer.apple.com/news/releases/ | to 2026-11-19 | Xcode 27.2 (2026-10-29); iOS 27.2.1 (2026-11-09); betas | V | No iOS 27.0 entry found |
| APL-04 | Upcoming Requirements; submissions news; Submitting | https://developer.apple.com/news/upcoming-requirements/ ; https://developer.apple.com/news/?id=k1mtkt1k ; https://developer.apple.com/app-store/submitting/ | 2026-04-28; 2026-09-09 | iOS 26 SDK required now; iOS 27 SDK + iOS 15 target from April 2027 | V | Month only |
| APL-05 | iPhone models compatible with iOS 27 | https://support.apple.com/guide/iphone/iphone-models-compatible-with-ios-27-iphe3fa5df43/ios | n/s | iPhone 11 and later incl. iPhone 13 | V | — |
| APL-06 | iOS & iPadOS 27 Release Notes | https://developer.apple.com/documentation/ios-ipados-release-notes/ios-ipados-27-release-notes | n/s | Launch-screen and scene life-cycle rules; Core AI; RealityKit splat "in an upcoming release" | V | Conflicts with PAN-31 on splats |
| APL-07 | Forum thread 836048: Xcode 26.5 can't run apps on iOS 27 beta | https://developer.apple.com/forums/thread/836048 | 2026-06/07 | DTS: older Xcode is not supported for newer major OS; supported paths | V | User reports anecdotal |
| APL-08 | ARKit: ARRaycastQuery, ARSession.raycast, ARWorldTrackingConfiguration, plane classification, device support, ARCoachingOverlayView | https://developer.apple.com/documentation/arkit/arraycastquery | n/s | Arbitrary-ray raycasts; estimatedPlane behaviour; A9/A12 requirements | V | — |
| APL-09 | ARKit: sceneDepth, ARDepthData, scene reconstruction, ARMeshClassification | https://developer.apple.com/documentation/arkit/arframe/scenedepth | n/s | LiDAR-only depth and mesh; z-depth; `.door` mesh class | V | — |
| APL-10 | ARKit: capturedImage, ARCamera.intrinsics/transform/imageResolution, iOS 27 viewRotationAngle APIs | https://developer.apple.com/documentation/arkit/arcamera/intrinsics | n/s | Sensor orientation, intrinsics convention, camera axes; iOS 27 deprecations | V | — |
| APL-11 | ARWorldMap; Saving and loading world data | https://developer.apple.com/documentation/arkit/arworldmap | n/s | Same-environment relocalisation | V | — |
| APL-12 | ARGeoTrackingConfiguration; ARGeoAnchor | https://developer.apple.com/documentation/arkit/argeotrackingconfiguration | n/s | Outdoor, A12+, "over 20 countries"; no city list | V | Türkiye availability unconfirmed |
| APL-13 | RealityKit: RealityView, SpatialTrackingSession.run(_:session:arConfiguration:), AnchorEntity, ARView, AccessibilityComponent, ViewAttachmentComponent (visionOS), CameraControls | https://developer.apple.com/documentation/realitykit/spatialtrackingsession | n/s | ARView not deprecated; own ARSession with RealityView; attachments visionOS-only; entity accessibility iOS 17 | V | VoiceOver behaviour untested |
| APL-14 | Vision framework and updates | https://developer.apple.com/documentation/vision | n/s | Face/human detection, segmentation, classification; no door/stairs detector | V | — |
| APL-15 | Core ML, Core AI, Create ML; coremltools (PyPI) | https://developer.apple.com/documentation/coreai ; https://pypi.org/project/coremltools | 2025-11-10 (coremltools 9.0) | Core AI new in iOS 27 | V | — |
| APL-16 | Foundation Models docs; Apple Intelligence support article | https://developer.apple.com/documentation/foundationmodels ; https://support.apple.com/en-us/121115 | 2026-11-05 | Image input iOS 27; Apple Intelligence devices (iPhone 15 Pro+); Turkish supported; iPhone 13 not supported | V | — |
| APL-17 | RoomPlan docs; WWDC22 10127; WWDC23 10192 | https://developer.apple.com/documentation/roomplan | 2022–2023 | LiDAR-only; categories; USD export; limits | V | No accuracy figures |
| APL-18 | MapKit: Identifying unique locations with Place IDs; MKMapItem; MKLocalSearch; throttling; Apple Maps Server API | https://developer.apple.com/documentation/mapkit/identifying-unique-locations-with-place-ids | n/s | Place IDs persistable as keys; throttling; 25,000 server calls/day | V | — |
| APL-19 | Apple Developer Program License Agreement, Attachment 6 (Maps) | https://developer.apple.com/support/terms/apple-developer-program-license-agreement/ | n/s | §2.2 no derived databases, §2.4 Apple map with Apple addresses, §2.5 temporary caching; Place ID exemption | V | — |
| APL-20 | iOS and iPadOS 27 – Feature Availability | https://www.apple.com/ios/feature-availability/ | n/s | Türkiye: navigation, traffic, satellite; no Look Around | V | — |
| APL-21 | Core Location authorization docs | https://developer.apple.com/documentation/corelocation/requesting-authorization-to-use-location-services | n/s | When In Use; reduced accuracy; temporary full accuracy | V | — |
| APL-22 | App Review Guidelines; updated-guidelines news | https://developer.apple.com/app-store/review/guidelines/ ; https://developer.apple.com/news/?id=ey6d8onl ; https://developer.apple.com/news/?id=92th7e5i | 2025-11-13; 2026-10-16 | 5.1.2(i) third-party AI; 2.5.14; 5.1.1; 5.1.2(vi); 4.2.1 | V | — |
| APL-23 | Privacy manifest files; Accessibility Nutrition Labels (App Store Connect Help) | https://developer.apple.com/documentation/bundleresources/privacy-manifest-files ; https://developer.apple.com/help/app-store-connect/manage-app-accessibility/ | n/s | Required-reason APIs incl. UserDefaults; nine-feature voluntary accessibility labels | V | No mandatory date |
| APL-24 | HIG Accessibility; HIG Augmented reality; accessibility APIs (Announcement, performAccessibilityAudit) | https://developer.apple.com/design/human-interface-guidelines/accessibility | 2025-06-09 alert | 44×44 pt default; 4.5:1 contrast; AR safety guidance | V | — |
| APL-25 | swift-openapi-generator (GitHub) | https://github.com/apple/swift-openapi-generator | 1.14.4, 2026-11-05 | OpenAPI 3.0/3.1 (3.2 preliminary); incubating | V | — |
| APL-26 | SwiftData and Swift Testing docs; WWDC26 274 | https://developer.apple.com/documentation/swiftdata | 2026 | `MKMapItem.Identifier` storage caveat; iOS 27 additions | V | — |
| APL-27 | Models with a LiDAR Scanner; iPhone spec pages | https://support.apple.com/guide/iphone/aside/iphc07537a89/27/ios/27 | n/s | LiDAR on Pro models 12–18; not on iPhone 13/16e/17/17e/Air | V | Absence checked by keyword |

## GEO — Geodata, backend, infrastructure, hosting

| ID | Source | URL | Date | Supports | St. | Limitations |
|---|---|---|---|---|---|---|
| GEO-01 | OSM Wiki accessibility keys (wheelchair, toilets:wheelchair, entrance, door, automatic_door, width, step_count, kerb, incline, surface, smoothness, handrail, ramp, highway=elevator, tactile_paving) | https://wiki.openstreetmap.org/wiki/Key:wheelchair | edited 2025–2026 | Tag definitions; data-quality caveats | V | Community-edited |
| GEO-02 | taginfo: wheelchair values (OSMF) | https://taginfo.openstreetmap.org/api/4/key/values?key=wheelchair | 2026-11-27 | ~4.07 M objects; 316 distinct values | V | Objects, not POIs |
| GEO-03 | Geofabrik taginfo Türkiye | https://taginfo.geofabrik.de/europe:turkey/ | 2026-11-25 | 15,287 Turkish objects with `wheelchair=*` | V | Extract boundary |
| GEO-04 | Hacar & Öztürk Hacar, wheelchair-tagged OSM data in European capitals (IGD 2021) | https://publish.mersin.edu.tr/index.php/igd/article/view/444 | 2021 | Ankara behind other capitals | U | Host unreachable |
| GEO-05 | Open Database License 1.0 | https://opendatacommons.org/licenses/odbl/1-0/ | n/s | Derivative vs collective databases; produced works; §4.3–4.6 | V | Summariser |
| GEO-06 | OSMF Attribution Guidelines | https://osmfoundation.org/wiki/Licence/Attribution_Guidelines | edited 2026-09-10 | Visible "© OpenStreetMap contributors" | V | — |
| GEO-07 | OSMF Community Guidelines (Horizontal Layers, Collective Database, Substantial, Produced Work, Geocoding) | https://osmfoundation.org/wiki/Licence/Community_Guidelines | 2014–2017 | Share-alike boundaries; < 100 features insubstantial | V | Guidance; courts decide |
| GEO-08 | Nominatim Usage Policy | https://operations.osmfoundation.org/policies/nominatim/ | n/s | ≤ 1 request/s; no autocomplete | V | — |
| GEO-09 | Tile Usage Policy | https://operations.osmfoundation.org/policies/tiles/ | n/s | Tile rules (not needed with MapKit) | V | — |
| GEO-10 | Overpass API (OSM Wiki) | https://wiki.openstreetmap.org/wiki/Overpass_API | edited 2026-11-25 | ≤ 10,000 queries/day; commercial use should self-host | V | — |
| GEO-11 | Geofabrik Türkiye extract; OSM Import Guidelines | https://download.geofabrik.de/europe/turkey.html ; https://wiki.openstreetmap.org/wiki/Import/Guidelines | 2026 | ODbL extract (~625 MB); import process | V | — |
| GEO-12 | İBB Açık Veri searches (engelli, asansör, erişilebilir) | https://data.ibb.gov.tr/dataset?q=engelli | updated 2026-02-11 | Charging points, elevator counts; no place-accessibility dataset | V | Files not opened |
| GEO-13 | İBB Açık Veri Lisansı v1.0 | https://data.ibb.gov.tr/license | © 2020 | Commercial use with attribution | V | — |
| GEO-14 | İzmir Açık Veri: Engelli Şarj İstasyonları | https://acikveri.bizizmir.com/tr/dataset/engelli-sarj-istasyonlari-konum-verisi | 2026-09-04 | CC BY 4.0 dataset | V | — |
| GEO-15 | Şeffaf Ankara Açık Veri Lisansı | https://seffaf.ankara.bel.tr/resources/images/hakkimizda/lisans.pdf | 2022 | CC BY 4.0-based licence | V | No accessibility dataset found |
| GEO-16 | Erişilebilirlik SSS (Ministry of Family and Social Services) | https://www.aile.gov.tr/sss/engelli-ve-yasli-hizmetleri-genel-mudurlugu/erisilebilirlik/ | n/s | Accessibility certificates via provincial commissions; no public list found | V | — |
| GEO-17 | Coğrafi Veri İzinleri Yönetmeliği (Resmî Gazete 33400); N Partners commentary | https://www.resmigazete.gov.tr/eskiler/2026/10/20261014-1.htm ; https://npartners.com.tr/tr/cografi-veri-izinleri-yonetmeligi/ | 2026-10-14 | Permit regime for some commercial geodata activities | V/S | Applicability needs counsel |
| GEO-18 | Apple DPLA Attachment 6; Place IDs article | see APL-18, APL-19 | n/s | Only Place IDs may be stored | V | — |
| GEO-19 | Node.js previous releases; schedule.json; release-schedule announcement | https://nodejs.org/en/about/previous-releases | 2026-03-10 (blog) | Node 26 LTS since 2026-10-28; Node 24 maintenance; new yearly model | V | — |
| GEO-20 | NestJS releases; npm metadata | https://github.com/nestjs/nest/releases | 2026 | NestJS 12.6.x; Fastify 5 adapter | V | Year from third parties |
| GEO-21 | NestJS docs: migration guide, OpenAPI, rate limiting | https://docs.nestjs.com/migration-guide | n/s | ESM core; Standard Schema validation; throttling | V | — |
| GEO-22 | Prisma releases and dist-tags; Prisma 8 blog and docs (PostGIS extension, release status) | https://github.com/prisma/prisma/releases ; https://www.prisma.io/blog/prisma-orm-8-closes-330-most-requested-issues | 2026-10-12 | `latest` = 8.0.0 RC; 7.10.1 stable; 7→8 converter rejects PostGIS | V | RC docs may change |
| GEO-23 | Prisma 7 docs (changelog, TypedSQL, schema reference) | https://www.prisma.io/changelog/2025-11-19 | 2025-11-19 | Driver adapters; `Unsupported` fields absent from client | V | — |
| GEO-24 | Drizzle ORM PostgreSQL extensions; releases | https://orm.drizzle.team/docs/extensions/pg | 2026 | `geometry()` columns, GiST; 0.45 stable, 1.0 RC | V | — |
| GEO-25 | Kysely (npm) | https://registry.npmjs.org/kysely/latest | n/s | 0.29.x | V | — |
| GEO-26 | @nestjs/swagger source and npm | https://github.com/nestjs/swagger | n/s | Default `openapi: 3.0.0` | V | 3.1 output unverified |
| GEO-27 | Swift OpenAPI Generator supported features | https://github.com/apple/swift-openapi-generator | 1.14.4 | 3.0.3/3.1; multipart; no `securitySchemes` | V | — |
| GEO-28 | nestjs-zod (GitHub, npm) | https://github.com/BenLorantfy/nestjs-zod | issues 2026-08/11 | Peer dependency NestJS ≤ 11 | V | — |
| GEO-29 | PostgreSQL versioning; PostgreSQL 19 release | https://www.postgresql.org/support/versioning/ | 2026-11-19 | Current majors and minors | V | — |
| GEO-30 | PostGIS 3.7.0 release | https://postgis.net/2026/10/PostGIS-3.7.0/ | 2026-10-30 | PostGIS 3.7 for PG 14–19 | V | — |
| GEO-31 | docker-postgis README and tags; imresamu/postgis | https://github.com/postgis/docker-postgis | n/s | Official images amd64 only; third-party arm64 test builds | V | — |
| GEO-32 | Homebrew postgis formula | https://formulae.brew.sh/api/formula/postgis.json | n/s | Builds against postgresql@18/@19, arm64 bottles | V | — |
| GEO-33 | Redis licences; Valkey | https://redis.io/legal/licenses/ ; https://valkey.io | 2025-05-01; 2026-11-26 | Redis 8 AGPL option; Valkey BSD | V | — |
| GEO-34 | BullMQ docs (incl. PostgreSQL backend) | https://docs.bullmq.io/guide/postgresql | n/s | Redis/Valkey/Dragonfly and optional PostgreSQL backend | V | — |
| GEO-35 | Cloudflare R2 pricing, presigned URLs, limits | https://developers.cloudflare.com/r2/pricing/ | 2026-10-30 / 11-12 | Prices, free tier, presigned URL rules | V | — |
| GEO-36 | MinIO repository; Docker Hub; coverage | https://github.com/minio/minio | archived 2026-04-25 | Not maintained; images removed | V/S | Timeline secondary |
| GEO-37 | LocalStack 2026.03.0; Garage; SeaweedFS | https://blog.localstack.cloud/localstack-for-aws-release-2026-03-0/ ; https://github.com/seaweedfs/seaweedfs | 2026-03-23 | LocalStack auth token; S3-compatible alternatives | V | Garage licence unconfirmed |
| GEO-38 | sharp docs; file-type | https://sharp.pixelplumbing.com/api-output ; https://github.com/sindresorhus/file-type | v0.35.5 | Metadata stripping, autoOrient, pixel limits, no HEIC in prebuilt binaries; magic-byte sniffing | V | — |
| GEO-39 | Amazon S3 pricing | https://aws.amazon.com/s3/pricing/ | feed 2026-11-25 | Comparison rates; egress | V | — |
| GEO-40 | Render pricing and docs | https://render.com/pricing | n/s | $7 web, Postgres from $6; PostGIS; Frankfurt | V | — |
| GEO-41 | Fly.io pricing and Managed Postgres docs | https://fly.io/docs/about/pricing/ | n/s | ~$7.73/month 1 GB in Frankfurt; PostGIS only if enabled at creation | V | — |
| GEO-42 | Railway pricing and regions | https://railway.com/pricing | n/s | Usage pricing; Amsterdam | V | — |
| GEO-43 | Neon pricing, PostGIS, regions | https://neon.com/pricing | n/s | Free plan with PostGIS; Frankfurt/London | V | — |
| GEO-44 | DigitalOcean; Hetzner Cloud pricing | https://www.digitalocean.com/pricing/managed-databases ; https://www.hetzner.com/cloud/ | n/s | Managed Postgres from $15.15; VPS from ~€5.49 | V | Stock changes |
| GEO-45 | Cloudflare Quick Tunnels; ngrok free plan limits | https://developers.cloudflare.com/cloudflare-one/networks/connectors/cloudflare-tunnel/do-more-with-tunnels/trycloudflare/ ; https://ngrok.com/docs/pricing-limits/free-plan-limits/ | 2026-09-30 | Testing-only tunnels; no SSE; request limits | V | — |
| GEO-46 | App Transport Security; NSAllowsLocalNetworking; NSLocalNetworkUsageDescription | https://developer.apple.com/documentation/security/preventing-insecure-network-connections | n/s | TLS requirements; raw IP blocked by default since iOS 17 | V | — |
| GEO-47 | RFC 9457 Problem Details; @nestjs/throttler | https://www.rfc-editor.org/rfc/rfc9457.html | 2023-07 | Error format; rate limiting | V | — |

## SDG — SDGs, CRPD, statistics, Turkish law and standards, participatory design

| ID | Source (publisher) | URL | Date | Supports | St. | Limitations |
|---|---|---|---|---|---|---|
| SDG-01 | Global indicator framework after 2026 refinement (UNSD) | https://unstats.un.org/sdgs/indicators/indicators-list/ | E/CN.3/2026/12 (2026-03) | Exact wording of targets 10.2, 10.3, 11.2, 11.3, 11.7, 4.a, 17.18 and indicators; disaggregation | V | — |
| SDG-02 | SDG metadata 11.2.1, 11.7.1, 4.a.1, 10.3.1 (UNSD) | https://unstats.un.org/sdgs/metadata/files/Metadata-11-07-01.pdf | 2024–2025 | Indicator definitions; 4.a.1 covers schools only | V | — |
| SDG-03 | CRPD Articles 2, 4, 9 (UN DESA) | https://social.desa.un.org/issues/disability/crpd/article-9-accessibility | n/s | Art. 9 accessibility; Art. 4(3) consultation | V | — |
| SDG-04 | CRPD status (UN Treaty Collection) | https://treaties.un.org/Pages/ViewDetails.aspx?src=TREATY&mtdsg_no=IV-15&chapter=4&clang=_en | n/s | Türkiye signed 2007-03-30, ratified 2009-09-28 | V | — |
| SDG-05 | CRPD Committee General Comment No. 7 | https://documents.un.org/api/symbol/access?j=G1833654&t=pdf | 2018-11-09 | Accessible participation; covering participants' costs | V | — |
| SDG-06 | CRPD Committee concluding observations on Turkey (CRPD/C/TUR/CO/1) | https://documents.un.org/api/symbol/access?s=CRPD/C/TUR/CO/1&l=en&t=pdf | 2019-10-01 | Limited progress on accessibility deadlines; need for detailed data | V | 2019 |
| SDG-07 | Disability fact sheet (WHO) | https://www.who.int/news-room/fact-sheets/detail/disability-and-health | 2023-03-07 | 1.3 billion (16 %, 1 in 6) | V | All impairments |
| SDG-08 | Global report on health equity for persons with disabilities (WHO) | https://www.who.int/teams/noncommunicable-diseases/sensory-functions-disability-and-rehabilitation/global-report-on-health-equity-for-persons-with-disabilities | 2022-12-02 | Method (GBD 2021); transport barriers up to 15×; universal design costs 0.5–1 % | V | Full text read from a third-party copy |
| SDG-09 | Global Report on Assistive Technology news release (WHO/UNICEF) | https://www.who.int/news/item/16-05-2022-almost-one-billion-children-and-adults-with-disabilities-and-older-persons-in-need-of-assistive-technology-denied-access--according-to-new-report | 2022-05-16 | 2.5 billion need assistive products | V | Includes all product types |
| SDG-10 | Assistive technology fact sheet (WHO) | https://www.who.int/news-room/fact-sheets/detail/assistive-technology | 2024-01-02 | 80 million need a wheelchair; 5–35 % have access | V | — |
| SDG-11 | Wheelchair provision guidelines (WHO) | https://www.who.int/news/item/05-06-2023-who-releases-new-wheelchair-provision-guidelines | 2023-06-05 | "At least 80 million (1 %)"; rATA mobility difficulty 12.0 % across 27 countries | V | rATA unadjusted; Türkiye not sampled |
| SDG-12 | Washington Group Short Set questionnaire | https://www.washingtongroup-disability.com/ | 2022-10-11 | Mobility question wording | V | — |
| SDG-13 | Disability and Development Report 2024 (UN DESA) | https://desapublications.un.org/ | © 2024 | 43 % find transport inaccessible; crowdsourced accessibility data (1.7 M+ points) recommended for monitoring | V | Unedited full text; crowd sample bias |
| SDG-14 | Clarke et al., Am J Epidemiol 168(5) (doi:10.1093/aje/kwn185) | https://pubmed.ncbi.nlm.nih.gov/18667526/ | 2008 | Street condition and mobility disability (4× odds) | V | Chicago only |
| SDG-15 | Rimmer et al., Am J Prev Med 26(5) | https://pubmed.ncbi.nlm.nih.gov/15165658/ | 2004 | Built environment as main barrier theme | V | US, qualitative |
| SDG-16 | Ministry of Family and Social Services statistics bulletins | https://www.aile.gov.tr/media/151788/eyhgm_istatistik_bulteni_kasim_23.pdf | 2023-11; 2022-01 | TÜİK 2011 (6.9 %; walking/stairs 3.3 %, 2,313,000); national registry 2,511,950; inspections | V | 2011 data; static registry |
| SDG-17 | Turkey Health Survey 2025 (TÜİK) via news reports | https://www.dunya.com/saglik/turkiyenin-saglik-karnesi-aciklandi-mevcut-tablo-alarm-veriyor-haberi-827065 | 2026-06-02 | Stairs difficulty 6.0 % (15+) | S | TÜİK portal not readable; definitions unverified |
| SDG-18 | Law No. 5378 on Persons with Disabilities (consolidated) | https://www.mevzuat.gov.tr/MevzuatMetin/1.5.5378.pdf | 2005, amended | Art. 7; provisional Arts. 2–3 (deadline 2013-07-07; commissions; fines) | V | Revalued fines unverified |
| SDG-19 | Erişilebilirlik İzleme ve Denetleme Yönetmeliği (consolidated) | https://www.mevzuat.gov.tr/File/GeneratePdf?mevzuatNo=18614&mevzuatTur=KurumVeKurulusYonetmeligi&mevzuatTertip=5 | 2013, amended 2016 | Commissions, monitoring system, certificates, standards list | V | — |
| SDG-20 | Planlı Alanlar İmar Yönetmeliği (consolidated to 2026-07-01) | https://www.mevzuat.gov.tr/MevzuatMetin/yonetmelik/7.5.23722.pdf | 2017, amended 2026 | TS 9111 mandatory (Art. 30(9)); ramp slopes by rise; doors; thresholds; elevators | V | Applies in areas with implementation zoning plans |
| SDG-21 | Zoning Law No. 3194 | https://www.mevzuat.gov.tr/MevzuatMetin/1.5.3194.pdf | consolidated | Additional Art. 1 (accessibility) | V | — |
| SDG-22 | Resmî Gazete 2012-09-14 No. 28411 | https://www.resmigazete.gov.tr/eskiler/2012/09/20120914-11.htm | 2012-09-14 | TS 12576 mandatory in public procurement | V | — |
| SDG-23 | Erişilebilirlik Kılavuzu – Binalar, 2nd ed. (Ministry) | https://www.aile.gov.tr/media/193494/erisilebilirlik_kilavuzu_binalar_24.pdf | 2024 | Route ≥ 90 cm, corridors ≥ 120 cm, 150 cm turning, ramps, thresholds; TS 9111 (2023) cited | V | Guidance, not the standard |
| SDG-24 | Konutlarda Yaşlılar İçin Erişilebilirlik ve Güvenlik Rehberi (Ministry) | https://www.aile.gov.tr/media/202721/konutlarda_yaslilar_-icin_erisilebilirlik_ve_guvenlik_rehberi.pdf | 2025 | Level changes; sidewalk widths | V | — |
| SDG-25 | Erişilebilirlik SSS (Ministry) | https://www.aile.gov.tr/sss/engelli-ve-yasli-hizmetleri-genel-mudurlugu/erisilebilirlik/ | n/s | Standards are sold by TSE | V | — |
| SDG-26 | Ministry 2025 activity report | https://www.aile.tr/media/289547/faaliyet-raporu-2025-pdf.pdf | 2025 | 2025 inspections; circulars 2025/4 and 2025/10 (web/mobile accessibility) | V | Circular text not read |
| SDG-27 | 2010 ADA Standards (US DOJ) | https://www.ada.gov/law-and-regs/design-standards/2010-stds/ | 2010 | Ramp 1:12; doors 32 in; routes 36 in; turning 60 in; thresholds ½ in; handrails | V | US only |
| SDG-28 | Approved Document M Vol. 2 (UK) | https://assets.publishing.service.gov.uk/media/66f6c5eec71e42688b65ee11/ADM__V2_with_2024_amendments.pdf | 2024-10-01 | UK ramp gradients, doors, corridors, lifts | V | England only |
| SDG-29 | CEN-CENELEC accessibility page | https://www.cencenelec.eu/areas-of-work/cen-cenelec-topics/accessibility/ | n/s | EN 17210:2021 title | V | Catalogue not readable |
| SDG-30 | ISO 21542 (Wikipedia, citing iso.org/standard/71860) | https://en.wikipedia.org/wiki/ISO_21542 | n/s | ISO 21542:2021 existence | S | ISO page blocked |
| SDG-31 | Involving Users; Involving Users in Evaluating (W3C WAI) | https://www.w3.org/WAI/planning/involving-users/ | 2020-05-05; 2024-04-30 | Diverse participants, compensation, do not generalise from few | V | — |
| SDG-32 | Engelsiz Üniversite Ödülleri (YÖK) | https://proje.yok.gov.tr/tr/page/633 | n/s | Orange/green/blue flags; applications with the disability unit | V | — |
| SDG-33 | Yükseköğretim Kurumları Engelliler Danışma ve Koordinasyon Yönetmeliği | https://www.mevzuat.gov.tr/File/GeneratePdf?mevzuatNo=14214&mevzuatTur=KurumVeKurulusYonetmeligi&mevzuatTertip=5 | 2010, amended 2013–2014 | University disability units; campus accessibility duty | V | — |
| SDG-34 | Law No. 6698 (KVKK), Art. 6 | see PRV-01 | — | Health data special category | V | — |
