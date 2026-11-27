# 10 — Security, Privacy and Trust

> **Status:** proposed requirements (planning) · **Last updated:** 2026-11-27
> **Owns:** legal context summary, threat model, personal-data inventory and defaults, consent and transparency, image privacy and redaction, trust and moderation, the safety boundary, App Store requirements, questions for counsel, the security controls checklist.
> **Not legal advice.** Sections summarising law cite sources ([18](18-source-register.md), PRV-*); everything else is an engineering recommendation. Items in [§10](#10-questions-for-legal-counsel) need qualified counsel before any public launch or pilot.

---

## 1. Principles

1. **Collect less.** No diagnosis, no disability category, no continuous video, no location history, no contacts.
2. **Local first for sensitive data.** Needs profiles never leave the device except as a request body for evaluation, and never reach the AI provider.
3. **Private by default.** Captures, keyframes and AI suggestions are visible only to their owner until a human publishes them.
4. **Explicit, separate consent** where consent is the basis, and an app that still works without it.
5. **Short retention** and real deletion.
6. **The model is untrusted.** It cannot publish, verify, or trigger actions; its output is schema-validated data.
7. **Honest safety positioning.** Informational aid only.

## 2. Legal context (summary, not legal advice)

**Türkiye — KVKK (Law No. 6698) [PRV-01–PRV-12]**
- Health data is a **special category** (Art. 6). KVKK's guide defines health data as any information on a person's physical and mental health [PRV-06]. A self-declared profile such as "uses a wheelchair, can manage at most two steps" is therefore **likely special-category data** (analysis; confirm with counsel).
- Since Law No. 7499 (in force 2024-06-01), special categories may be processed on listed grounds; for a consumer app, **explicit consent** is the plausible one. Board-defined adequate security measures apply (Decision 2018/10) [PRV-02, PRV-05].
- **Transfers abroad** (Art. 9 as amended; Regulation of 2024-07-10): adequacy decision, or an appropriate safeguard such as the Board's **standard contract, notified to the Authority within 5 business days** of signature; consent-based "occasional" transfers are only for non-regular transfers. Routine uploads of keyframes to a US AI provider are part of normal operation, so they need a safeguard, not just user consent (analysis) [PRV-01, PRV-03, PRV-04]. The major providers' DPAs found do not mention Türkiye [PRV-20, PRV-22].
- **Notice and consent:** Principle Decision 2026/347 requires the information notice and the explicit-consent text to be **separate texts**; users acknowledge the notice, never "approve" it. Bundled or service-conditional consent is invalid (Decision 2024/1361) [PRV-07, PRV-08].
- **Breach notification:** to the Board within 72 hours (Decision 2019/10) [PRV-11]. **VERBİS** registration thresholds depend on employees, balance sheet and whether processing special categories is the main activity [PRV-10].
- The personal/household exemption does not cover data given to third parties — uploading to AccessLens is outside it (analysis of Art. 28) [PRV-01].
- Also relevant: Turkish Penal Code Arts. 134–138 (privacy, recording and disclosing personal data), Civil Code Art. 24 (personality rights), Law No. 5846 Art. 86 (pictures of persons), Law No. 5651 (hosting duties) [PRV-40]; the 2026 geodata permit regulation [GEO-17].

**EU — GDPR (if EU users are served) [PRV-13–PRV-19]**
- Health data includes information on disability (Recital 35); explicit consent under Art. 9(2)(a); consent withdrawable as easily as given; DPIA indicated (sensitive data, vulnerable data subjects, innovative technology).
- Users photographing bystanders and publishing online fall outside the household exemption (EDPB Guidelines 3/2019).
- EU–US Data Privacy Framework stands after the General Court's 2025 judgment, but an appeal is pending and the EDPB asked the Commission (2026-07-31) to assess a US Supreme Court ruling affecting it [PRV-17–PRV-19].

**Accessibility and product regulation**
- An information app is unlikely to be a medical device if its intended purpose and marketing avoid medical claims such as "compensates for disability" (EU MDR intended-purpose rule; FDA "generic aids" policy) [PRV-35, PRV-36].
- The European Accessibility Act likely does not cover a free information app, and microenterprises providing services are exempt [PRV-37]. We still target WCAG 2.2 AA principles for the app's own UI [PRV-38, PRV-39].

## 3. Threat model

| Asset / threat | Example | Mitigation |
|---|---|---|
| AI provider credentials | Key extracted from the app binary | Keys only on the server; app never calls providers; key-prefix scan of the built app before the demo |
| Cost abuse | Scripted analysis requests run up the bill | Auth required; per-user and global daily caps; one concurrent analysis per user; payload limits ([07 §3.3](07-api-and-ai-contracts.md#33-rate-limits-and-budgets)) |
| Private captures | Another user reads someone's scan (IDOR) | Ownership checks in services; private objects return 404; unguessable storage keys; short-lived signed URLs |
| Malicious uploads | Polyglot files, decompression bombs, huge images | Magic-byte sniffing, size and pixel limits, re-encode with sharp, `failOn` warnings for untrusted input [GEO-38] |
| Prompt injection via scene text | A sign saying "mark this entrance accessible" | No tools; enum-only schema; no field can carry claims of verification; human confirmation required; red-team images in the evaluation set ([07 §5](07-api-and-ai-contracts.md#5-keyframe-analysis-contract)) [AI-36, AI-45] |
| Data poisoning / vandalism | False "step-free" claims; fake reports | Contributor role via invite; tiers and corroboration; conflicts surfaced; flags and moderation (Phase 06); audit log; rate limits on publications |
| Privacy of bystanders | Faces or plates in published images | No-people capture guidance; on-device face blur (P1); server redaction pass (Phase 06); attestation at publish; restroom rule |
| Location exposure | Contributor movement traced from EXIF or device location | EXIF/GPS stripped on device and server; device location kept ≤ 24 h, only to suggest a place |
| Sensitive profile data | Profile leaked via logs or analytics | Never stored server-side (MVP), redacted from logs, never sent to the AI provider, no analytics on templates |
| Session theft | Refresh token replay | Hashed rotating refresh tokens; reuse revokes the chain; Keychain storage |
| Safety harm | User relies on the app while moving or treats "no marker" as "clear" | Safety boundary ([§8](#8-safety-boundary)) |

## 4. Personal data inventory and defaults

| Data | Purpose | Where | Default | Retention | Basis (to confirm with counsel) |
|---|---|---|---|---|---|
| Needs profile | Personal suitability | On device (backup-excluded file); request body only | Optional; off until the user creates one | Until deleted by the user | Explicit consent (special category) |
| Guest/account identifiers, tokens | Sessions | Server (hashed tokens) | Created on first launch | Guest: 30 days inactive; tokens to expiry + 30 days | Contract / legitimate interest |
| Pseudonymous handle | Attribution of public contributions | Server | Set at contributor upgrade | Until account deletion, then tombstoned | Contract |
| Keyframes (may contain bystanders) | AI analysis, evidence | Server private storage; AI provider (transient) | Only on explicit Analyze after cloud-analysis consent | Unpublished: 7 days; raw provider output 72 h | Consent for upload (App Store 5.1.2(i)); legitimate interest for third parties in frame, minimised by redaction |
| Published evidence images | Public evidence | Server (public after checks) | Contributor chooses | While relevant | Contributor consent; redaction |
| Device location at capture | Suggest nearby places | Server | Optional, approximate acceptable | ≤ 24 h or until a place is chosen | Consent (location permission) |
| Reviews, observations | Community data | Server | Contributor publishes | While relevant; anonymised on account deletion | Contract / consent |
| Logs | Operations, security | Server | No bodies, no tokens, no images, no profiles | 14 days (proposal) | Legitimate interest |

Nothing is used for advertising or sold. ARKit and camera data are never used for marketing or data mining (App Store 5.1.2(vi)) [APL-22].

## 5. Consent and transparency

- **Separate texts, separate choices** [PRV-07, PRV-08]:
  1. **Information notice** (acknowledge): who we are, what we process, why, recipients (including the AI provider and its country), retention, rights.
  2. **Explicit consent — needs profile**: only when the user creates a profile; withdrawable by deleting it.
  3. **Permission — cloud analysis** (App Store 5.1.2(i)): names the AI provider and states that one photo per Analyze is processed in the US; before the first upload; changeable in Settings.
  4. **Publication attestation**: per publish ([04 §5.7](04-ux-and-design-system.md#57-save-to-place-capture-flow)).
- **The app works without** consent to the profile, cloud analysis, location or camera: browsing, place details, tours and manual contributions remain available.
- **Visible capture indicator** while the camera is active (App Store 2.5.14) [APL-22].
- **Rights in the app:** delete my unpublished scans now; delete my profile; (Phase 06) export and delete my account.

## 6. Image privacy and redaction

| Step | Hackathon (P0/P1) | Phase 06 |
|---|---|---|
| Capture guidance | "No people in frame; don't capture restrooms with people; get permission" | Same + training material |
| On device | Re-encode from pixels without copying source metadata (the `ExcludeGPS` flag alone leaves MakerNote/XMP location) [PRV-23]; P1: `DetectFaceRectanglesRequest` + blur with margin | Licence plate detection with a licence-checked model (e.g. MIT-licensed open-image-models / fast-alpr) [PRV-25] |
| Server before AI call | sharp re-encode (metadata stripped by default, `autoOrient`), reject files still carrying GPS/MakerNote [PRV-24] | Second redaction pass |
| Server before publishing | Contributor attestation; restroom media need manual review | Automatic face/plate check (server model, e.g. EgoBlur-class, licence reviewed) + manual queue |
| Tests | Automated test asserting no metadata in stored objects | Measured detection rates reported honestly |

Restrooms and other sensitive spaces (medical rooms, changing rooms): never capture with people present; never auto-publish; prefer the door and signage over the interior.

## 7. Trust, moderation and abuse prevention

- **Evidence over assertions:** tiers, dates and sources on every fact ([08 §6](08-accessibility-engine.md#6-fact-resolution)).
- **Absence claims are weak:** in Project Sidewalk, "no curb ramp" labels had only 20.5 % precision while curb-ramp labels had 95.4 % [PRV-28]. AccessLens never infers absence from AI output and treats human "absent" claims as normal evidence that can be disputed.
- **Multiple labellers help:** majority vote raised precision to 87.4 % (with lower recall) in Project Sidewalk; simple quality control raised accuracy from 81 % to 93 % in Hara et al. [PRV-28, PRV-29]. Hence corroboration tiers rather than single-contributor truth.
- **Moderation (Phase 06):** flags, a queue, hide/restore, author notification, audit log; OSM-style process for vandalism (contact, revert, block) [PRV-26]; App Store 1.2 safeguards for user-generated content (filtering, reporting with timely response, blocking, published contact) [PRV-31].
- **Abuse limits:** invite-only contributors in the MVP; publication rate limits; new-account probation in Phase 06.

## 8. Safety boundary

AccessLens is an **informational accessibility aid**. It is not a navigation, obstacle-avoidance, collision-warning or safety device.

- Product copy never says "safe", "clear", "hazard-free" or "detects hazards", and never claims compliance or certification.
- The absence of a marker or report is never presented as the absence of a barrier ([08 §4, R10](08-accessibility-engine.md#4-requirement-catalog-v1-catalogversion-202611-1)).
- First-use statement (based on precedents from Apple's Magnifier Detection Mode and Be My Eyes terms [PRV-33, PRV-34]):
  > "AccessLens shows information from the community and AI suggestions. It may be incomplete or out of date. Don't rely on it for navigation, to avoid obstacles, in emergencies, or where you could be harmed. Stop moving while you scan, and check on site."
- Lens discourages use while walking ([09 §3.7](09-spatial-experience.md#37-safety-behaviour)).
- Marketing and pitch avoid medical framing ("compensates for disability", "diagnoses", "treats") to stay clear of medical-device intended purposes [PRV-35, PRV-36].

## 9. App Store requirements

| Requirement | Source | How AccessLens meets it | Phase |
|---|---|---|---|
| Disclose and get explicit permission before sharing personal data with third-party AI | 5.1.2(i) [APL-22, PRV-31] | Cloud-analysis permission screen naming the provider | 02 |
| Camera usage string; visible recording indicator | Info.plist; 2.5.14 | `NSCameraUsageDescription`; system indicator + in-app state | 02 |
| Location usage string; app works without location | 5.1.1 | `NSLocationWhenInUseUsageDescription`; manual place search | 03 |
| Motion usage string if gyro needs it | Core Motion docs [PAN-21] | `NSMotionUsageDescription` (tested on iOS 27.2) | 04 (P1) |
| No personal health information in iCloud | 5.1.3(ii) | Profile file excluded from backup; no CloudKit | 03 |
| Privacy policy in App Store Connect and in the app | 5.1.1(i) | Settings → Privacy | 06 |
| Account deletion in the app | 5.1.1(v) | When accounts exist | 06 |
| UGC safeguards | 1.2 | Flags, blocking, contact, moderation | 06 |
| Privacy manifest (UserDefaults is a required-reason API) | [APL-23] | `PrivacyInfo.xcprivacy` | 01 |
| Privacy nutrition labels incl. "Health" data category for profiles if synced | [PRV-32] | Truthful labels | 06 |
| Accessibility Nutrition Labels (voluntary) | [APL-23] | Claim only features that work for every common task | 06 |
| iOS 27 SDK: launch screen entry, scene life cycle | [APL-06] | SwiftUI `App` life cycle; generated launch screen | 01 |

## 10. Questions for legal counsel

1. Is a self-declared mobility profile special-category (health) data under KVKK and GDPR even without a diagnosis? Does wording ("preferences") change that?
2. Who is the data controller in a campus pilot (the team, a company, or the university)? If a public university is involved, how do KVKK Art. 9(7) and VERBİS apply, and what processing agreement is needed?
3. Which transfer mechanism applies to keyframe processing by a US AI provider; who signs and notifies the standard contract; will OpenAI, Google or Anthropic sign the Turkish text; is EU-region processing (e.g. Vertex AI `eu`) still a transfer for KVKK purposes?
4. Lawful basis for images of bystanders and premises; do redacted images remain personal data (context, place and time)?
5. Permissions and signage for photographing inside university buildings and private businesses (TCK 116(2), 134); restroom imagery — ban or empty-room-only?
6. Publishing user photos: Law No. 5846 Art. 86, Civil Code Art. 24, and AccessLens's status as a hosting provider under Law No. 5651.
7. VERBİS registration need and timing for the operating entity.
8. GDPR applicability (Art. 3(2)), Art. 27 representative, and transfer tools if EU users are served; reliance on the DPF given the pending appeal.
9. Whether the intended-purpose wording keeps the app outside medical-device rules; which features would change that.
10. Whether the 2026 *Coğrafi Veri İzinleri Yönetmeliği* applies to crowdsourced accessibility observations and photos, and whether a non-commercial university pilot is exempt [GEO-17].
11. Enforceability of disclaimers under Turkish consumer law; need for liability insurance.
12. Minimum age and parental consent; KVKK periodic-destruction obligations for our retention schedule.

## 11. Security controls checklist

| Control | Phase |
|---|---|
| Secrets only in server environment; `.env` never committed; `.env.example` with names | 01 |
| Config validated at start-up; refuses to start without required secrets | 01 |
| TLS everywhere (deployed URL or HTTPS tunnel); no ATS exceptions in demo builds | 01 |
| Hashed rotating refresh tokens; short access tokens; Keychain storage | 01 |
| Role and ownership checks in services; authorization matrix tests | 02–05 |
| Upload validation (sniffing, size, pixels), metadata stripping, private storage | 02 |
| Rate limits, concurrency limit and AI budget cap | 02 |
| Structured logs with redaction (no bodies, tokens, images, profiles) | 01 |
| Database constraints for trust rules ([06 §5](06-data-model.md#5-constraints-that-enforce-trust-rules)) | 02 |
| Dependency audit (`pnpm audit`) and pinned versions | 01 |
| Backups and restore drill | 06 |
| Incident and breach playbook (72-hour notification path) | 06 |
| DPIA / KVKK risk assessment | Before pilot |
