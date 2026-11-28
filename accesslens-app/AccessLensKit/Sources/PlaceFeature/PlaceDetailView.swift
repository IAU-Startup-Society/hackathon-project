import APIClient
import DesignSystem
import Domain
import SwiftUI

/// Place page (04 §5.4): header, personal result for the active profile, an injectable slot for other features'
/// sections (the app target puts TourFeature's tour entry there), general facts by checkpoint, visitor experiences
/// and sources. Facts and the personal result are separate (08 §1 rule 2).
public struct PlaceDetailView<Extra: View>: View {
    @Environment(\.placesService) private var placesService
    @Environment(\.suitabilityService) private var suitabilityService
    @Environment(\.observationFactsService) private var factsService
    private let placeID: UUID
    private let profileChip: AnyView?
    private let extraSections: Extra

    /// - Parameters:
    ///   - placeID: the place to show.
    ///   - profileChip: "For: Me" chip from the app target (ProfileFeature's switcher).
    ///   - extraSections: sections placed after the personal result, each shown as a card (e.g. the tour entry).
    public init(placeID: UUID, profileChip: AnyView? = nil, @ViewBuilder extraSections: () -> Extra) {
        self.placeID = placeID
        self.profileChip = profileChip
        self.extraSections = extraSections()
    }

    public var body: some View {
        PlaceDetailContent(
            model: PlaceDetailModel(placeID: placeID, placesService: placesService, suitabilityService: suitabilityService),
            verification: FactVerificationModel(service: factsService, announce: { text in
                AccessibilityNotification.Announcement(text).post()
            }),
            profileChip: profileChip,
            extraSections: extraSections
        )
        .id(placeID)
    }
}

extension PlaceDetailView where Extra == EmptyView {
    public init(placeID: UUID, profileChip: AnyView? = nil) {
        self.init(placeID: placeID, profileChip: profileChip) { EmptyView() }
    }
}

struct PlaceDetailContent<Extra: View>: View {
    @State var model: PlaceDetailModel
    @State var verification: FactVerificationModel
    let profileChip: AnyView?
    let extraSections: Extra
    @Environment(\.activeProfile) private var activeProfile

    var body: some View {
        let profile = activeProfile.activeProfileBody
        Group {
            switch model.detail {
            case .loading:
                ProgressView { Text("Loading place…", bundle: .module) }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let error):
                ErrorStateView(
                    title: String(localized: "Couldn't load this place", bundle: .module),
                    message: PlaceText.message(for: error),
                    retry: { Task { await model.loadDetail() } }
                )
            case .loaded(let detail):
                loaded(detail)
            }
        }
        .background(Color.al.canvas)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await model.loadDetail()
            await model.loadReviews()
        }
        .task { await verification.loadAccess() }
        .task(id: profile) { await model.evaluate(profile: profile) }
        .onChange(of: model.announcement) { _, status in
            guard let status else { return }
            AccessibilityNotification.Announcement(
                String(localized: "Result updated: \(StatusStyle(status: status).label)", bundle: .module)
            ).post()
            model.clearAnnouncement()
        }
    }

    @State private var titleVisible = false

    private func loaded(_ detail: PlaceDetail) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                PlaceHeader(detail: detail)
                PersonalResultCard(model: model, detail: detail, profileChip: profileChip)
                // Other features' sections (tours, routes) style themselves: no card around them (no card-in-card).
                if Extra.self != EmptyView.self {
                    extraSections
                }
                FactsSection(detail: detail, verification: verification) {
                    // Tiers and states may change after a verdict: reload the facts and the personal result.
                    await model.loadDetail()
                    await model.retryEvaluation()
                }
                RouteChainSection(placeID: detail.id) // P05-T06, hidden until the place has links
                ReviewsSection(reviews: model.reviews)
                SourcesLine(sources: detail.sources)
            }
            .padding(.horizontal, Spacing.page)
            .padding(.top, Spacing.xs)
            .padding(.bottom, Spacing.xl)
        }
        .alHardScrollEdge([.top, .bottom])
        // The name shows in the bar only once the header has scrolled away (no duplicate title on arrival).
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top > 90
        } action: { _, visible in
            titleVisible = visible
        }
        // System title (Dynamic Type, Large Content Viewer), set only after the header has scrolled away.
        .navigationTitle(Text(verbatim: titleVisible ? detail.name : ""))
    }
}

// MARK: - Header

/// Identity: category tile, large name, category and freshness, fixture labels. No photo exists in the place model
/// (docs/ui-redesign/01 §3), so the header is an intentional no-image layout rather than a placeholder picture.
struct PlaceHeader: View {
    let detail: PlaceDetail

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            IconTile(systemImage: CategorySymbol.name(for: detail.category), tint: Color.al.onAccent, fill: Color.al.accent, size: 52)
            Text(detail.name)
                .font(.alPageTitle)
                .foregroundStyle(Color.al.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: Spacing.xs) {
                Text(PlaceText.category(detail.category))
                if let updated = detail.evidence?.lastObservedAt ?? detail.lastUpdatedAt {
                    Text(verbatim: "·").accessibilityHidden(true)
                    Text("Updated \(updated.formatted(.relative(presentation: .named)))", bundle: .module)
                }
            }
            .font(.subheadline)
            .foregroundStyle(Color.al.inkSecondary)
            if detail.isFixture || detail.sources?.fromFixture == true {
                HStack(spacing: Spacing.xs) {
                    if detail.isFixture { FixtureLabel() }
                    if detail.sources?.fromFixture == true {
                        Tag(Text("Facts from a demo fixture", bundle: .module), systemImage: "flask")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Personal result

/// "For your needs": the consumer conclusion first (status + the one reason that matters + which entrance), then
/// how much is known, then every reason on demand. A barrier for a must-have is never averaged away: the engine's
/// status is shown as is (08 §1), with the status colour as a top stripe *and* glyph + words.
struct PersonalResultCard: View {
    let model: PlaceDetailModel
    let detail: PlaceDetail
    let profileChip: AnyView?
    @State private var showAllReasons = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
                : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.s))
            layout {
                Text("For your needs", bundle: .module)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.al.inkSecondary)
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let profileChip { profileChip }
            }
            content
        }
        .padding(Spacing.m)
        .padding(.top, Spacing.xxs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .alSurface()
        .overlay(alignment: .top) {
            stripe
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }

    /// Status colour as a 4 pt top stripe (decorative; the glyph and words carry the meaning).
    @ViewBuilder
    private var stripe: some View {
        if case .loaded(let result) = model.result {
            let style = StatusStyle(status: result.status)
            Rectangle()
                .fill(style.token.color)
                .frame(height: 4)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.result {
        case .noProfile:
            Text("Set up your needs to see whether this place meets them.", bundle: .module)
                .font(.body)
                .foregroundStyle(Color.al.ink)
                .fixedSize(horizontal: false, vertical: true)
        case .loading:
            ProgressView { Text("Checking your needs…", bundle: .module) }
                .frame(maxWidth: .infinity, minHeight: HitArea.minimum)
        case .failed(let error):
            Text(PlaceText.message(for: error))
                .foregroundStyle(Color.al.ink)
                .fixedSize(horizontal: false, vertical: true)
            Button { Task { await model.retryEvaluation() } } label: {
                Text("Retry", bundle: .module)
            }
            .buttonStyle(.alSecondary)
        case .loaded(let result):
            loaded(result)
        }
    }

    @ViewBuilder
    private func loaded(_ result: SuitabilityResult) -> some View {
        let style = StatusStyle(status: result.status)
        HStack(alignment: .center, spacing: Spacing.s) {
            Image(systemName: style.systemImage)
                .font(.title2.weight(.semibold))
                .foregroundStyle(style.showsGapDot ? ColorToken.statusMeets.color : style.token.color)
                .overlay(alignment: .topTrailing) {
                    if style.showsGapDot {
                        Circle().fill(ColorToken.statusGaps.color).frame(width: 9, height: 9).offset(x: 2, y: -2)
                    }
                }
                .accessibilityHidden(true)
            Text(style.label)
                .font(.title3.weight(.bold))
                .foregroundStyle(style.token.color)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("place.status")
        }
        switch result.status {
        case .noData:
            Text("No accessibility info yet — be the first to add some.", bundle: .module)
                .foregroundStyle(Color.al.ink)
                .fixedSize(horizontal: false, vertical: true)
        case .noMustHavesSet:
            Text("Choose at least one must-have in your needs profile for a personal result.", bundle: .module)
                .foregroundStyle(Color.al.ink)
                .fixedSize(horizontal: false, vertical: true)
        default:
            EmptyView()
        }
        if let lead = result.lead {
            Text(SuitabilityText.sentence(lead))
                .font(.body)
                .foregroundStyle(Color.al.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("place.leadReason")
        }
        if let entrance = result.chosenEntrance {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                Image(systemName: "door.left.hand.open")
                    .foregroundStyle(Color.al.ink)
                    .accessibilityHidden(true)
                Text("Use this entrance: \(entrance.name)", bundle: .module)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.al.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, Spacing.s)
            .padding(.vertical, Spacing.xs)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.al.subtle, in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
            .accessibilityElement(children: .combine)
        }
        if result.coverage.applicable > 0 {
            CoverageMeter(known: result.coverage.known, applicable: result.coverage.applicable)
                .padding(.top, Spacing.xxs)
        }
        if result.isFixture {
            Text("Result computed from demo fixture data.", bundle: .module)
                .font(.footnote)
                .foregroundStyle(Color.al.inkSecondary)
        }
        if !result.results.isEmpty || !result.inactiveRequirements.isEmpty {
            Hairline().padding(.top, Spacing.xxs)
            DisclosureGroup(isExpanded: $showAllReasons) {
                AllReasonsList(result: result, detail: detail)
            } label: {
                Text("See all reasons", bundle: .module)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.al.ink)
                    .frame(minHeight: HitArea.minimum)
                    .accessibilityIdentifier("place.allReasons")
            }
            .tint(Color.al.ink)
        }
    }
}

/// "Evidence answers 3 of your 7 needs" with one segment per need (known = ink, unknown = hairline). Data
/// completeness is shown separately from the result, never folded into it.
struct CoverageMeter: View {
    let known: Int
    let applicable: Int

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("Evidence answers \(known) of your \(applicable) needs", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(Color.al.ink)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 3) {
                ForEach(0..<max(applicable, 1), id: \.self) { index in
                    Capsule()
                        .fill(index < known ? Color.al.ink : Color.al.separator)
                        .frame(height: 6)
                }
            }
            .accessibilityHidden(true)
        }
    }
}

/// Reasons grouped Must-haves · Important · Nice to have (04 §5.4), plus inactive requirements.
struct AllReasonsList: View {
    let result: SuitabilityResult
    let detail: PlaceDetail

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            ForEach([Importance.critical, .important, .preferred], id: \.self) { importance in
                let lines = result.results(importance)
                let inactive = result.inactiveRequirements.filter { $0.importance == importance }
                if !lines.isEmpty || !inactive.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.s) {
                        Text(SuitabilityText.importanceGroup(importance))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.al.inkSecondary)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(lines) { line in
                            ReasonRow(result: line, checkpointName: checkpointName(line))
                        }
                        ForEach(inactive, id: \.requirementID) { item in
                            InactiveRow(item: item)
                        }
                    }
                }
            }
        }
        .padding(.top, Spacing.xs)
    }

    private func checkpointName(_ line: RequirementResult) -> String? {
        if let id = line.checkpointID, let checkpoint = detail.checkpoints.first(where: { $0.id == id }) { return checkpoint.name }
        return line.message.args["checkpoint"]?.string
    }
}

struct ReasonRow: View {
    let result: RequirementResult
    let checkpointName: String?

    var body: some View {
        let state = SuitabilityText.state(result.state)
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Image(systemName: state.glyph)
                .font(.body.weight(.bold))
                .foregroundStyle(PlaceText.stateColor(result.state))
                .frame(minWidth: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(SuitabilityText.requirement(result.requirementID))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.al.ink)
                Text(state.label)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.al.ink)
                Text(SuitabilityText.sentence(result))
                    .font(.subheadline)
                    .foregroundStyle(Color.al.ink)
                if let meta = metaLine {
                    Text(meta)
                        .font(.footnote)
                        .foregroundStyle(Color.al.inkSecondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("reason-\(result.requirementID.rawValue)")
    }

    /// "Main entrance · Confirmed by a contributor · 7 days ago".
    private var metaLine: String? {
        var parts: [String] = []
        if let checkpointName { parts.append(checkpointName) }
        if let tier = result.bestTier { parts.append(SuitabilityText.tier(tier, venueDeclared: result.isVenueDeclaredOnly)) }
        if let date = result.newestObservedAt { parts.append(date.formatted(.relative(presentation: .named))) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

struct InactiveRow: View {
    let item: InactiveRequirement

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
            Image(systemName: "slider.horizontal.3")
                .foregroundStyle(Color.al.ink)
                .frame(minWidth: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(SuitabilityText.requirement(item.requirementID))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.al.ink)
                Text(SuitabilityText.needsParameter(item.parameter))
                    .font(.subheadline)
                    .foregroundStyle(Color.al.ink)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("inactive-\(item.requirementID.rawValue)")
    }
}

// MARK: - Facts

/// "Access details" (was "What's here", 04 §5.4): general facts grouped by checkpoint, not personalised. Each
/// checkpoint is one grouped surface with hairline-separated rows; provenance (tier · checked) stays under each
/// value because it is the evidence, not decoration.
struct FactsSection: View {
    let detail: PlaceDetail
    var verification: FactVerificationModel?
    var onRecorded: () async -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionHeader(
                Text("Access details", bundle: .module),
                subtitle: Text("The same for everyone — not personalised.", bundle: .module)
            )
            let groups = Self.groups(detail)
            if groups.isEmpty {
                Text("No accessibility info yet — be the first to add some.", bundle: .module)
                    .foregroundStyle(Color.al.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .alCard()
            }
            ForEach(groups, id: \.title) { group in
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: Spacing.xs) {
                        Image(systemName: group.systemImage)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.al.ink)
                            .accessibilityHidden(true)
                        Text(group.title)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Color.al.ink)
                            .accessibilityAddTraits(.isHeader)
                    }
                    .padding(.bottom, group.sharedMeta == nil ? Spacing.xs : 0)
                    // Same tier and date for every fact here: say it once under the title instead of on each row.
                    if let shared = group.sharedMeta {
                        Text(shared)
                            .font(.footnote)
                            .foregroundStyle(Color.al.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, Spacing.xxs)
                            .padding(.bottom, Spacing.s)
                    }
                    ForEach(Array(group.facts.enumerated()), id: \.offset) { index, fact in
                        if index > 0 { Hairline().padding(.vertical, Spacing.xs) }
                        VStack(alignment: .leading, spacing: Spacing.xs) {
                            FactRow(fact: fact, showsMeta: group.sharedMeta == nil)
                            if let verification, verification.canVerify(fact, in: detail) {
                                FactVerifyBar(fact: fact, model: verification, onRecorded: onRecorded)
                            }
                        }
                    }
                }
                .alCard()
            }
            if let verification { VerificationNote(access: verification.access, detail: detail) }
        }
    }

    struct FactGroup {
        let title: String
        let systemImage: String
        let facts: [PlaceFact]

        /// The provenance line when every fact in the group has the same one (and there is more than one fact).
        var sharedMeta: String? {
            let metas = facts.map { FactRow.meta($0) }
            guard metas.count > 1, let first = metas.first, let line = first, metas.allSatisfy({ $0 == line }) else { return nil }
            return line
        }
    }

    /// Checkpoints in page order, then place-level facts.
    static func groups(_ detail: PlaceDetail) -> [FactGroup] {
        let facts = detail.facts ?? []
        var groups: [FactGroup] = detail.checkpoints.compactMap { checkpoint in
            let own = facts.filter { $0.checkpointID == checkpoint.id }
            return own.isEmpty ? nil : FactGroup(title: checkpoint.name, systemImage: symbol(checkpoint.type), facts: own)
        }
        let known = Set(detail.checkpoints.map(\.id))
        let rest = facts.filter { $0.checkpointID == nil || !known.contains($0.checkpointID!) }
        if !rest.isEmpty { groups.append(FactGroup(title: String(localized: "Whole place", bundle: .module), systemImage: "building.2", facts: rest)) }
        return groups
    }

    static func symbol(_ type: CheckpointType) -> String {
        switch type {
        case .entrance: "door.left.hand.open"
        case .elevator: "arrow.up.arrow.down.square"
        case .restroom: "toilet"
        case .ramp: "arrow.up.right"
        case .stairs: "stairs"
        case .corridor: "arrow.left.and.right"
        case .lobby: "building.2"
        case .room: "door.left.hand.closed"
        case .seatingArea: "chair"
        case .parking: "parkingsign"
        case .outdoorPath: "figure.walk"
        default: "mappin.and.ellipse"
        }
    }
}

struct FactRow: View {
    let fact: PlaceFact
    /// False when the group already states this provenance once (same tier and date for every fact).
    var showsMeta = true
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xxs))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.s))
            layout {
                Text(FactText.label(fact.key))
                    .foregroundStyle(Color.al.ink)
                if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: Spacing.s) }
                Text(FactText.value(fact))
                    .font(.body.monospacedDigit())
                    .foregroundStyle(Color.al.ink)
                    .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
            }
            .fixedSize(horizontal: false, vertical: true)
            if let note = stateNote {
                Label { Text(note) } icon: { Image(systemName: fact.state == .conflicting ? "notequal" : "clock.badge.exclamationmark") }
                    .font(.footnote)
                    .foregroundStyle(Color.al.ink)
            }
            if showsMeta, let meta = metaLine {
                Text(meta)
                    .font(.footnote)
                    .foregroundStyle(Color.al.inkSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var stateNote: String? {
        switch fact.state {
        case .conflicting: return String(localized: "Reports disagree", bundle: .module)
        case .stale:
            guard let date = fact.lastObservedAt else { return String(localized: "May have changed", bundle: .module) }
            return String(localized: "Checked \(date.formatted(.relative(presentation: .named))) — may have changed", bundle: .module)
        default: return nil
        }
    }

    private var metaLine: String? { Self.meta(fact) }

    /// "Confirmed by a contributor · Checked 5 hours ago".
    nonisolated static func meta(_ fact: PlaceFact) -> String? {
        var parts: [String] = []
        if let tier = fact.tier { parts.append(SuitabilityText.tier(tier, venueDeclared: fact.notes.contains("VENUE_DECLARED_ONLY"))) }
        if fact.state != .stale, let date = fact.lastObservedAt {
            parts.append(String(localized: "Checked \(date.formatted(.relative(presentation: .named)))", bundle: .module))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

// MARK: - Reviews and sources

/// "Visitor experiences" (04 §5.4): structured summary and recent reviews. Not evidence for the engine.
struct ReviewsSection: View {
    let reviews: ReviewList?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionHeader(Text("Visitor experiences", bundle: .module))
            VStack(alignment: .leading, spacing: Spacing.s) {
                if let reviews, reviews.summary.count > 0 {
                    let s = reviews.summary
                    Text("Step-free entry: \(s.stepFreeYes) yes · \(s.stepFreePartly) partly · \(s.stepFreeNo) no", bundle: .module)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.al.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(reviews.items.prefix(3).enumerated()), id: \.element.id) { _, review in
                        Hairline()
                        VStack(alignment: .leading, spacing: Spacing.xxs) {
                            if let body = review.body {
                                Text(verbatim: body)
                                    .foregroundStyle(Color.al.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Text(byline(review))
                                .font(.footnote)
                                .foregroundStyle(Color.al.inkSecondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                } else {
                    Text("No visitor experiences yet.", bundle: .module)
                        .foregroundStyle(Color.al.inkSecondary)
                }
            }
            .alCard()
        }
    }

    private func byline(_ review: Review) -> String {
        let when = review.updatedAt.formatted(.relative(presentation: .named))
        if let handle = review.authorHandle { return String(localized: "\(handle) · \(when)", bundle: .module) }
        return when
    }
}

/// "Sources: AccessLens contributors (12) · Venue-declared (0)" (04 §5.4).
struct SourcesLine: View {
    let sources: PlaceSources?

    var body: some View {
        if let sources {
            Label {
                Text("Sources: AccessLens contributors (\(sources.communityObservations)) · Venue-declared (\(sources.venueDeclaredObservations))", bundle: .module)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "info.circle")
            }
            .font(.footnote)
            .foregroundStyle(Color.al.inkSecondary)
        }
    }
}

// MARK: - Shared text

enum PlaceText {
    static func message(for error: DomainError) -> String {
        switch error {
        case .offline: String(localized: "You're offline. Check your connection and try again.", bundle: .module)
        case .notFound: String(localized: "This place isn't available any more.", bundle: .module)
        case .unreachable: String(localized: "Can't reach the AccessLens service. Check the build's API address, then try again.", bundle: .module)
        case .rateLimited: String(localized: "Too many requests. Wait a moment and try again.", bundle: .module)
        default: String(localized: "Something went wrong on our side. Try again.", bundle: .module)
        }
    }

    static func stateColor(_ state: RequirementState) -> Color {
        switch state {
        case .satisfied: ColorToken.statusMeets.color
        case .notSatisfied: ColorToken.statusBarrier.color
        case .conflicting: ColorToken.statusConflicting.color
        case .unknown, .unknownValue: ColorToken.statusCannotConfirm.color
        case .notApplicable: Color.al.inkSecondary
        }
    }

    static func category(_ category: PlaceCategory) -> String {
        switch category {
        case .education: String(localized: "Education", bundle: .module)
        case .government: String(localized: "Government", bundle: .module)
        case .health: String(localized: "Health", bundle: .module)
        case .culture: String(localized: "Culture", bundle: .module)
        case .foodDrink: String(localized: "Food and drink", bundle: .module)
        case .retail: String(localized: "Shop", bundle: .module)
        case .transportHub: String(localized: "Transport", bundle: .module)
        case .park: String(localized: "Park", bundle: .module)
        case .sports: String(localized: "Sports", bundle: .module)
        case .religious: String(localized: "Place of worship", bundle: .module)
        case .office: String(localized: "Office", bundle: .module)
        case .accommodation: String(localized: "Accommodation", bundle: .module)
        case .other, .unknown: String(localized: "Other", bundle: .module)
        }
    }
}

#Preview("Fixture place") {
    NavigationStack {
        PlaceDetailView(placeID: FixtureData.fixturePlaceID)
    }
}
