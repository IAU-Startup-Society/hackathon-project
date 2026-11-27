import Domain
import Foundation

/// The whole tour as plain content for the text tour and VoiceOver (04 §5.8, 09 §6.2): every stop in tour order,
/// its hotspots in server (reading) order and its exits in server order. Pure, so it is unit-tested.
public struct TextTourContent: Hashable, Sendable {
    public struct Point: Hashable, Sendable, Identifiable {
        public var id: UUID
        public var title: String
        /// Feature name or "Information point"; nil when the title already is the feature name.
        public var kindLine: String?
        public var facts: [String]
        public var tier: String?
        public var observedDate: String?
        public var isFixture: Bool
    }

    public struct Exit: Hashable, Sendable, Identifiable {
        public var id: UUID
        public var toNodeID: UUID
        public var line: String
    }

    public struct Stop: Hashable, Sendable, Identifiable {
        public var id: UUID
        public var heading: String
        public var position: String
        public var floor: String?
        public var checkpoint: String?
        public var isPanorama: Bool
        public var points: [Point]
        public var exits: [Exit]
    }

    public var title: String
    public var kindLabel: String
    public var isFixture: Bool
    public var stops: [Stop]

    public static func build(_ tour: TourDetail, locale: Locale) -> TextTourContent {
        TextTourContent(
            title: tour.title.resolved(for: locale),
            kindLabel: TourStrings.kindLabel(tour.kind),
            isFixture: tour.isFixture,
            stops: tour.nodes.map { stop($0, in: tour, locale: locale) }
        )
    }

    public static func stop(_ node: TourNode, in tour: TourDetail, locale: Locale) -> Stop {
        Stop(
            id: node.id,
            heading: node.caption.resolved(for: locale),
            position: TourStrings.stopPosition(node.summary.stopNumber, of: node.summary.stopCount),
            floor: node.floorLabel.map(TourStrings.floor),
            checkpoint: node.checkpoint.map { TourStrings.checkpoint($0.name) },
            isPanorama: node.projection != .flat,
            points: node.hotspots.map { point($0, locale: locale) },
            exits: node.links.map { link in
                Exit(
                    id: link.id,
                    toNodeID: link.toNodeID,
                    line: TourStrings.exitLine(link.label.resolved(for: locale), target: tour.node(id: link.toNodeID), locale: locale)
                )
            }
        )
    }

    public static func point(_ hotspot: Hotspot, locale: Locale) -> Point {
        let title = TourStrings.hotspotTitle(hotspot, locale: locale)
        guard let observation = hotspot.observation else {
            return Point(id: hotspot.id, title: title, kindLine: TourStrings.infoPoint, facts: [], tier: nil, observedDate: nil, isFixture: false)
        }
        let featureName = TourStrings.featureName(observation.feature)
        return Point(
            id: hotspot.id,
            title: title,
            kindLine: featureName == title ? nil : featureName,
            facts: TourStrings.facts(observation.attributes),
            tier: TourStrings.tier(observation.verificationLevel),
            observedDate: TourStrings.observedDate(observation.observedAt, locale: locale),
            isFixture: observation.isFixture
        )
    }
}
