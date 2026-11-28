import APIClient
import DesignSystem
import Domain
import SwiftUI

/// "Route through the building" (P05-T06): checkpoints in order from the entrance, how each one is linked, and its
/// key general facts. A link only records how spots are connected — never whether the route is usable (09 §6.4),
/// so nothing here is coloured or worded as a result. Hidden until the place has at least one link from the start.
struct RouteChainSection: View {
    let placeID: UUID
    @Environment(\.checkpointChainService) private var service
    @State private var chain: CheckpointChain?

    var body: some View {
        Group {
            if let chain, chain.hasLinks {
                RouteChainCard(chain: chain)
            }
        }
        .task(id: placeID) {
            // Optional section: on failure it simply stays hidden; the rest of the page is unaffected.
            chain = try? await service.chain(placeID: placeID)
        }
    }
}

struct RouteChainCard: View {
    let chain: CheckpointChain

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SectionHeader(
                Text("Route through the building", bundle: .module),
                subtitle: Text("Links only record how spots are connected, not whether a route is usable.", bundle: .module)
            )
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(chain.steps.enumerated()), id: \.element.id) { index, step in
                    RouteChainStepRow(step: step, linkLine: ChainText.linkLine(step, in: chain), isLast: index == chain.steps.count - 1)
                }
                if let line = ChainText.unreachedLine(chain) {
                    Hairline().padding(.vertical, Spacing.s)
                    Label {
                        Text(line).fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "link.badge.plus")
                    }
                    .font(.footnote)
                    .foregroundStyle(Color.al.inkSecondary)
                }
            }
            .alCard()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("place.routeChain")
    }
}

/// One checkpoint in the ordered sequence: numbered node on a neutral rail, title, how it is linked, key facts.
struct RouteChainStepRow: View {
    let step: ChainStep
    let linkLine: String?
    var isLast = false

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.s) {
            VStack(spacing: 0) {
                Text(verbatim: "\(step.position)")
                    .font(.footnote.weight(.bold).monospacedDigit())
                    .foregroundStyle(Color.al.onBrand)
                    .frame(width: 26, height: 26)
                    .background(Color.al.brand, in: Circle())
                if !isLast {
                    Rectangle()
                        .fill(Color.al.separator)
                        .frame(width: 2)
                        .frame(maxHeight: .infinity)
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(ChainText.title(step))
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.al.ink)
                if let linkLine {
                    Text(linkLine)
                        .font(.subheadline)
                        .foregroundStyle(Color.al.ink)
                }
                ForEach(ChainText.factLines(step.item), id: \.self) { line in
                    Text(line)
                        .font(.footnote)
                        .foregroundStyle(Color.al.inkSecondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.bottom, isLast ? 0 : Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("Step \(step.position): \(ChainText.title(step))", bundle: .module))
        .accessibilityIdentifier("chain-step-\(step.position)")
    }
}

/// Plain-language text for the chain (04 §2): no result words, never "accessible route".
enum ChainText {
    /// Key facts shown per step; the full list stays in "Access details".
    static let maxFacts = 3

    /// "Main entrance · Floor: Ground".
    static func title(_ step: ChainStep) -> String {
        let name = step.item.checkpoint.name
        guard let floor = step.item.floorLabel else { return name }
        return String(localized: "\(name) · Floor: \(floor)", bundle: .module)
    }

    /// "Start", "Linked by elevator", or "Linked from Lobby by stairs" when the link starts at an earlier step.
    static func linkLine(_ step: ChainStep, in chain: CheckpointChain) -> String? {
        guard let via = step.via else { return String(localized: "Start", bundle: .module) }
        let mode = modeName(via.mode)
        if let from = chain.linkedFromName(step) {
            return String(localized: "Linked from \(from) by \(mode)", bundle: .module)
        }
        return String(localized: "Linked by \(mode)", bundle: .module)
    }

    /// "Steps: 3", "Elevator status: Working", then "and 2 more" or "No facts recorded here yet".
    static func factLines(_ item: ChainCheckpoint) -> [String] {
        guard !item.facts.isEmpty else { return [String(localized: "No facts recorded here yet", bundle: .module)] }
        var lines = item.facts.prefix(maxFacts).map { "\(FactText.label($0.key)): \(FactText.value($0))" }
        let rest = item.facts.count - maxFacts
        if rest > 0 { lines.append(String(localized: "and \(rest) more in Access details", bundle: .module)) }
        return lines
    }

    static func unreachedLine(_ chain: CheckpointChain) -> String? {
        guard !chain.unreached.isEmpty else { return nil }
        let names = chain.unreached.map(\.checkpoint.name).formatted(.list(type: .and))
        return String(localized: "Not linked yet: \(names)", bundle: .module)
    }

    static func modeName(_ mode: ConnectionMode) -> String {
        switch mode {
        case .walkway: String(localized: "walkway", bundle: .module)
        case .door: String(localized: "door", bundle: .module)
        case .ramp: String(localized: "ramp", bundle: .module)
        case .stairs: String(localized: "stairs", bundle: .module)
        case .elevator: String(localized: "elevator", bundle: .module)
        case .platformLift: String(localized: "platform lift", bundle: .module)
        case .escalator: String(localized: "escalator", bundle: .module)
        case .notSure, .unknown: String(localized: "a link of unknown type", bundle: .module)
        }
    }
}

#Preview("Route chain") {
    let lobby = UUID()
    let chain = CheckpointChain(
        placeID: UUID(), startCheckpointID: nil,
        steps: [
            ChainStep(position: 1, item: ChainCheckpoint(checkpoint: Checkpoint(id: UUID(), type: .entrance, name: "Main entrance", isFixture: true), floorLabel: "Ground")),
            ChainStep(position: 2, item: ChainCheckpoint(checkpoint: Checkpoint(id: lobby, type: .lobby, name: "Lobby", isFixture: true)), via: .init(connectionID: UUID(), fromCheckpointID: UUID(), mode: .door)),
        ],
        unreached: [ChainCheckpoint(checkpoint: Checkpoint(id: UUID(), type: .room, name: "Store room", isFixture: true))],
        isFixture: true
    )
    return ScrollView { RouteChainCard(chain: chain).padding() }
}
