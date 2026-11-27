import DesignSystem
import Domain
import SwiftUI

/// The observation card a hotspot opens (04 §5.8): feature, what was seen, verification tier, observed date,
/// and the "Demo fixture" label for fixture data. Info hotspots show their note only.
struct HotspotCardView: View {
    let hotspot: Hotspot
    let tourIsFixture: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    var body: some View {
        let point = TextTourContent.point(hotspot, locale: locale)
        ScrollView {
                VStack(alignment: .leading, spacing: Spacing.m) {
                    // In-content Done: navigation-bar buttons do not scale fully with Dynamic Type.
                    HStack {
                        Spacer(minLength: 0)
                        Button { dismiss() } label: {
                            Text(TourStrings.done)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(minWidth: HitArea.minimum, minHeight: HitArea.minimum)
                        }
                        .buttonStyle(NeutralButtonStyle())
                        .accessibilityIdentifier("hotspotCardDone")
                    }
                    if tourIsFixture || point.isFixture {
                        FixtureLabel()
                    }
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text(point.title)
                            .font(.title2.weight(.bold))
                            .foregroundStyle(Color.al.ink)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("hotspotCardTitle")
                        if let kindLine = point.kindLine {
                            Text(kindLine)
                                .font(.subheadline)
                                .foregroundStyle(Color.al.inkSecondary)
                        }
                    }
                    if hotspot.observation != nil {
                        section(TourStrings.factsHeading) {
                            if point.facts.isEmpty {
                                Text(TourStrings.noFacts).foregroundStyle(Color.al.inkSecondary)
                            } else {
                                ForEach(point.facts, id: \.self) { fact in
                                    Text(fact)
                                        .foregroundStyle(Color.al.ink)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        section(TourStrings.verificationHeading) {
                            if let tier = point.tier {
                                Text(tier).foregroundStyle(Color.al.ink)
                            }
                            Text(TourStrings.communityDisclaimer)
                                .font(.footnote)
                                .foregroundStyle(Color.al.inkSecondary)
                            if let date = point.observedDate {
                                Text(date)
                                    .font(.footnote)
                                    .foregroundStyle(Color.al.inkSecondary)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Spacing.m)
            }
        .background(Color.al.canvas)
        // Full height: room for every fact at accessibility text sizes; swipe down or Done to close.
        .presentationDetents([.large])
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title)
                .font(.headline)
                .foregroundStyle(Color.al.ink)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .fixedSize(horizontal: false, vertical: true)
        .alCard()
    }
}
