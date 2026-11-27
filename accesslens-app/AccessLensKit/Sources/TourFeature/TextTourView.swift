import DesignSystem
import Domain
import SwiftUI

/// Text tour (04 §5.8, 09 §6.2): the whole tour as an accessible list. Each stop is a heading (caption and
/// "Stop n of m"), then its points in server order (feature, key facts, tier, date) and its exits.
/// Never truncated: no line limits, works at AX3 and larger. Exits are described as where the next photo was taken,
/// never as an accessible or passable route (09 §6.4).
public struct TextTourView: View {
    private let content: TextTourContent
    private let header: AnyView?
    private let onShowStop: ((UUID) -> Void)?

    public init(content: TextTourContent, onShowStop: ((UUID) -> Void)? = nil) {
        self.init(content: content, header: nil, onShowStop: onShowStop)
    }

    /// `header` scrolls with the list (the viewer's Close / Photos buttons).
    init(content: TextTourContent, header: AnyView?, onShowStop: ((UUID) -> Void)? = nil) {
        self.content = content
        self.header = header
        self.onShowStop = onShowStop
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                if let header { header }
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(content.title)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Color.al.ink)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("textTourTitle")
                    TagLabel(text: content.kindLabel, systemImage: "text.justify.left")
                    if content.isFixture {
                        FixtureLabel()
                    }
                    Text(TourStrings.linksDisclaimer)
                        .font(.footnote)
                        .foregroundStyle(Color.al.inkSecondary)
                }
                ForEach(content.stops) { stop in
                    TextTourStopView(stop: stop, onShowStop: onShowStop)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.m)
        }
        // Keep scrolled text out from under the status bar (it would sit on the bar's pixels).
        .clipped()
        .background(Color.al.canvas)
        .accessibilityIdentifier("textTour")
    }
}

/// One stop of the text tour.
struct TextTourStopView: View {
    let stop: TextTourContent.Stop
    let onShowStop: ((UUID) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(stop.heading)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.al.ink)
                Text(stop.position)
                    .font(.subheadline)
                    .foregroundStyle(Color.al.inkSecondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("textTourStop-\(stop.id.uuidString.lowercased())")

            if stop.floor != nil || stop.checkpoint != nil {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    if let floor = stop.floor { Text(floor) }
                    if let checkpoint = stop.checkpoint { Text(checkpoint) }
                }
                .font(.subheadline)
                .foregroundStyle(Color.al.inkSecondary)
                .accessibilityElement(children: .combine)
            }

            Text(TourStrings.pointsHeading)
                .font(.headline)
                .foregroundStyle(Color.al.ink)
            if stop.points.isEmpty {
                Text(TourStrings.noPoints).foregroundStyle(Color.al.inkSecondary)
            }
            ForEach(stop.points) { point in
                PointRow(point: point)
            }

            Text(TourStrings.exitsHeading)
                .font(.headline)
                .foregroundStyle(Color.al.ink)
            if stop.exits.isEmpty {
                Text(TourStrings.noExits).foregroundStyle(Color.al.inkSecondary)
            }
            ForEach(stop.exits) { exit in
                Label {
                    Text(exit.line).foregroundStyle(Color.al.ink)
                } icon: {
                    Image(systemName: "arrow.forward").foregroundStyle(Color.al.inkSecondary).accessibilityHidden(true)
                }
                .accessibilityElement(children: .combine)
            }

            if let onShowStop, !stop.isPanorama {
                Button { onShowStop(stop.id) } label: {
                    Text(TourStrings.showStopPhoto)
                        .frame(maxWidth: .infinity, minHeight: HitArea.minimum)
                }
                .buttonStyle(NeutralButtonStyle())
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .alCard()
    }
}

struct PointRow: View {
    let point: TextTourContent.Point

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(point.title)
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.al.ink)
            if let kindLine = point.kindLine {
                Text(kindLine).font(.subheadline).foregroundStyle(Color.al.inkSecondary)
            }
            ForEach(point.facts, id: \.self) { fact in
                Text(fact).font(.subheadline).foregroundStyle(Color.al.ink)
            }
            if let tier = point.tier {
                Text(tier).font(.footnote).foregroundStyle(Color.al.inkSecondary)
            }
            if let date = point.observedDate {
                Text(date).font(.footnote).foregroundStyle(Color.al.inkSecondary)
            }
            if point.isFixture {
                FixtureLabel()
            }
        }
        .padding(.leading, Spacing.s)
        .overlay(alignment: .leading) {
            Rectangle().fill(Color.al.border).frame(width: 2)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview("Text tour") {
    TextTourView(content: TextTourContent.build(FixtureTours.walkthrough, locale: Locale(identifier: "en")))
}
