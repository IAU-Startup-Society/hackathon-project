# 07 — Privacy, provenance and verification

## 1. Structural evidence vs operational conditions

| | Structural evidence | Operational conditions |
|---|---|---|
| Stored in | `observations` + `measurements` (+ `verifications`) | `barrier_reports` |
| Examples | stairs with 6 steps, door 95 cm (tape), ramp 6 % (digital level) | elevator out of service, blocked corridor, construction |
| Who creates | contributors (reviewed), AI suggestions only after human confirmation | any signed-in user (incl. guests) |
| Lifecycle | draft → reviewed → published with a graph version; freshness windows in the engine | reported → confirmed → resolved/rejected; stale after recheck time |
| Effect on routes | decides satisfied/conflict/unknown | confirmed closure excludes; others make the segment unknown |

## 2. Verification levels shown to users

none · contributor_confirmed · community_corroborated · professionally_verified (existing `verification_level`, tiers 2–4 in the engine). Connection evidence entered through `addConnectionEvidence` is `manual` + `contributor_confirmed`. Measurements keep unit, method, uncertainty and date; visual/AR estimates are kept but never used for results.

## 3. Reports and personal data

- Report free text (≤ 280 chars) is visible **only** to contributors and the reporter, because it may name people. The public sees category, place, target, state and times.
- Reports carry no photos in this iteration (avoids capturing people; photos would need the redaction pipeline first).
- `is_test` reports are labelled "Test report" everywhere and are the only kind used in rehearsals.
- No moving people, faces or licence plates are recorded by the report flow.

## 4. Media

Existing pipeline (unchanged): presigned uploads, magic-byte checks, sharp re-encode that strips metadata, `public_media_is_clean` CHECK (public media must be ready, metadata-stripped and redaction-reviewed). Research note (02 §7): GPS removal on write does not remove MakerNote/custom XMP; the re-encode path drops all metadata, which is the safe choice; a future panorama import must re-add only GPano projection fields.

## 5. Permissions

Graph publication, connection evidence and report review require the contributor role (invite code). Drafts (private connection evidence) are invisible to viewers; enforced server-side and tested.

## 6. Retention

Reports: no automatic deletion yet (open question for the founder: e.g. delete closed reports after 90 days). Graph versions: kept (they are the audit trail of what routes were based on).
