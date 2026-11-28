# 11 — Next actions (founder, in order)

1. **Read** [STATUS](STATUS.md) (2 min).
2. **Run the full iOS suite** (the redesign is committed now) — command in [04 §1](04-ios-validation.md) (or trust the OpenAPIGenerator plugin in Xcode once). Send any failure to the owning session.
3. **Decide on the 4 contrast findings** under the iOS 26 top bars: fix the layouts or accept them — see [ui-redesign/08 §3](../ui-redesign/08-validation-and-screenshot-review.md).
3. **Connect and unlock the iPhone 13**, install *AccessLens Demo*, run the checklist in [04 §4](04-ios-validation.md).
4. **T Blok survey** with a tape measure — [05](05-t-blok-field-survey.md) (~45 min, 2 people). Then `pnpm graph:publish … --yes` and re-check the route.
5. **Capture ramp frames** if you pass a ramp (06 §3) — 10 minutes, no faces.
6. **Rehearse** the 5-minute demo [09 §2](09-hackathon-demo-runbook.md) and record the backup video.
7. **Push** the local commits when you are happy (`git fetch origin` first; 23 commits ahead after the redesign — `git rev-list --count origin/main..main`).

Follow-ups for the sessions (not for you): in-app *Publish map version* and *Add measurement* in AccessCapture (capture/redesign owner); re-run UI audits after the redesign commit.
