# 06 — Localization and accessibility

## 1. Localization

- Mechanism unchanged: each feature module's `Resources/Localizable.xcstrings` (English source, Turkish translations), loaded with `Bundle.module`; the app target's own catalog for app-level strings. No hard-coded user-facing strings were added (verbatim text is used only for names, numbers and the `·` separator).
- New entries were merged with a script that preserves each catalog's exact formatting (verified byte-identical round trip), so diffs show only additions.
- **Turkish voice:** the app already uses the polite *siz* form and "mekân" for place in ~800 strings. New strings follow it ("Nereye gitmek istiyorsunuz?", "İhtiyaçlarınızı gözden geçirin"). The brief's *sen* examples were not adopted, to avoid a mixed voice.
- **Plurals:** "N places · nearest first / sorted by name" carry English `one`/`other` variations ("1 place"); Turkish needs none after numerals.

### New and changed strings (EN → TR)

| Module | English | Türkçe |
|---|---|---|
| Explore | Where are you going? | Nereye gitmek istiyorsunuz? |
| Explore | Places in this area | Bu bölgedeki mekânlar |
| Explore | %lld places · nearest first | %lld mekân · en yakın önce |
| Explore | %lld places · sorted by name | %lld mekân · ada göre sıralı |
| Explore | View place | Mekânı görüntüle |
| Explore | Indoor tour | İç mekân turu |
| Explore | Filters · Has an indoor tour · Category · Clear filters | Filtreler · İç mekân turu olanlar · Kategori · Filtreleri temizle |
| Explore | %lld applied / None applied | %lld filtre uygulandı / Filtre uygulanmadı |
| Explore | No places match your filters | Filtrelerinize uyan mekân yok |
| Explore | Location is off — showing the campus | Konum kapalı — kampüs gösteriliyor |
| Explore | Move the map or search for a place by name. | Haritayı kaydırın ya da bir mekânı adıyla arayın. |
| Place | Access details (was "What's here") | Erişim bilgileri |
| Place | and %lld more in Access details | ve %lld bilgi daha "Erişim bilgileri" bölümünde |
| Profile | How do you get around? | Nasıl hareket ediyorsunuz? |
| Profile | Review your needs | İhtiyaçlarınızı gözden geçirin |
| Profile | Starting point: %@. Numbers below are template defaults, not measurements of you. | Başlangıç noktası: %@. Aşağıdaki sayılar şablonun varsayılan değerleridir, sizin ölçümleriniz değildir. |
| Profile | Default: %@ | Varsayılan: %@ |
| Profile | Save profile · Customize every need | Profili kaydet · Her ihtiyacı özelleştir |
| Profile | Step 1 of 2 · Step 2 of 2 | Adım 1/2 · Adım 2/2 |
| Profile | Must-haves | Olmazsa olmazlar |
| Profile | Get personal results on the map and on place pages. | Haritada ve mekân sayfalarında size özel sonuçlar alın. |
| App | Preferences | Tercihler |

Unchanged on purpose: every uncertainty and consent string ("Can't confirm your must-haves", "Links only record how spots are connected, not whether a route is usable.", the profile privacy text, the Lens safety and consent wording).

## 2. Accessibility

| Area | What was done | How it is checked |
|---|---|---|
| Contrast | New tokens computed to ≥ 4.5:1 text on canvas/surface/subtle in light, dark and Increase Contrast; ≥ 3:1 control borders; pins ≥ 5:1 | `DesignSystemTests` (WCAG maths over every pair) + UI-test accessibility audits |
| Increase Contrast | Dynamic tokens switch to high-contrast values (`accessibilityContrast == .high`) | Token unit tests; manual check pending |
| Colour not alone | Status = glyph + words + colour; filter state = count text + filled glyph + lime; active profile = check glyph + "Active" + lime tile; selected template = check + outline | Code review; audits |
| Dynamic Type | Text styles only; `IconTile` scales (capped 1.8×); Explore bottom bar stacks when it does not fit; search field grows; chip text wraps | Screenshots at AX sizes ([08](08-validation-and-screenshot-review.md)); audits |
| VoiceOver | Pins keep full labels; place card is a container with header trait on the name; filter button has label + value; decorative tiles/stripes/meters hidden; coverage stays as text; Step N of 2 is spoken text, the bars are hidden | UI tests query by identifier/label |
| Reduce Motion | Button press scale and card slide-in are disabled; transitions fall back to opacity | Code (`accessibilityReduceMotion`) |
| Reduce Transparency | No new glass: floating controls are solid surfaces; camera chrome uses solid scrims | Code |
| Hit targets | ≥ 44 pt everywhere; primary actions 54 pt | Audits (`hitRegion`) |
| Gesture alternatives | Map has a full list mode; tours keep the text tour (owner session) | — |
