import APIClient
import DesignSystem
import Domain
import SwiftUI

/// Small section listing a place's published tours (kind label, title, stop count); a row opens the viewer full
/// screen. Meant to be placed into the place detail screen by the app target.
public struct TourEntryView: View {
    @Environment(\.toursService) private var toursService
    @Environment(\.locale) private var locale
    private let placeID: UUID

    private enum LoadState: Equatable {
        case loading
        case loaded([TourSummary])
        case failed(DomainError)
    }

    @State private var state: LoadState = .loading
    @State private var presented: TourSummary?

    public init(placeID: UUID) {
        self.placeID = placeID
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            // Redesign (05 §2): the tour is the place page's main action — one card per tour with a single
            // "Explore inside" button, no card inside a card.
            SectionHeader(Text(TourStrings.exploreInsideHeading), subtitle: Text(TourStrings.recordedImagery))
            switch state {
            case .loading:
                ProgressView().frame(maxWidth: .infinity, minHeight: HitArea.primary).alCard()
            case .failed:
                HStack(spacing: Spacing.s) {
                    Text(TourStrings.toursFailed)
                        .foregroundStyle(Color.al.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button(TourStrings.retry) { Task { await load() } }
                        .buttonStyle(ALButtonStyle(.secondary, fullWidth: false))
                }
                .alCard()
            case .loaded(let tours) where tours.isEmpty:
                Text(TourStrings.noTours)
                    .foregroundStyle(Color.al.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .alCard()
            case .loaded(let tours):
                ForEach(tours) { tour in card(tour) }
            }
        }
        .task(id: placeID) { await load() }
        .fullScreenCover(item: $presented) { tour in
            TourViewerView(tourID: tour.id)
        }
    }

    private func card(_ tour: TourSummary) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(alignment: .center, spacing: Spacing.s) {
                IconTile(systemImage: TourStrings.kindSymbol(tour.kind), tint: Color.al.onAccent, fill: Color.al.accent, size: 48)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(tour.title.resolved(for: locale))
                        .font(.headline)
                        .foregroundStyle(Color.al.ink)
                    Text(verbatim: "\(TourStrings.kindLabel(tour.kind)) · \(TourStrings.stopCount(tour.stopCount))")
                        .font(.subheadline)
                        .foregroundStyle(Color.al.inkSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
            if tour.isFixture {
                FixtureLabel()
            }
            Button { presented = tour } label: {
                Label(TourStrings.exploreInside, systemImage: "arrow.up.left.and.arrow.down.right")
            }
            .buttonStyle(.alPrimary)
            .accessibilityLabel(Text(verbatim: "\(TourStrings.exploreInside), \(tour.title.resolved(for: locale))"))
            .accessibilityIdentifier("tourEntry-\(tour.id.uuidString.lowercased())")
        }
        .alCard()
    }

    private func load() async {
        do {
            state = .loaded(try await toursService.tours(placeID: placeID))
        } catch is CancellationError {
            return
        } catch let error as DomainError {
            state = .failed(error)
        } catch {
            state = .failed(.server(code: "internal_error", retryable: true, requestId: nil))
        }
    }
}

#Preview("Tours of the fixture place") {
    ScrollView {
        TourEntryView(placeID: FixtureData.fixturePlaceID).padding()
    }
}
