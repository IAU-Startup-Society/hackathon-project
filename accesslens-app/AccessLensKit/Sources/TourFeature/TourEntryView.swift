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
            Text(TourStrings.toursHeading)
                .font(.headline)
                .foregroundStyle(Color.al.ink)
                .accessibilityAddTraits(.isHeader)
            switch state {
            case .loading:
                ProgressView().frame(maxWidth: .infinity, minHeight: HitArea.minimum)
            case .failed:
                HStack(spacing: Spacing.s) {
                    Text(TourStrings.toursFailed)
                        .foregroundStyle(Color.al.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button(TourStrings.retry) { Task { await load() } }
                        .buttonStyle(NeutralButtonStyle())
                        .frame(minHeight: HitArea.minimum)
                }
            case .loaded(let tours) where tours.isEmpty:
                Text(TourStrings.noTours)
                    .foregroundStyle(Color.al.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            case .loaded(let tours):
                ForEach(tours) { tour in
                    Button { presented = tour } label: { row(tour) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("tourEntry-\(tour.id.uuidString.lowercased())")
                }
            }
        }
        .task(id: placeID) { await load() }
        .fullScreenCover(item: $presented) { tour in
            TourViewerView(tourID: tour.id)
        }
    }

    private func row(_ tour: TourSummary) -> some View {
        HStack(alignment: .center, spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                TagLabel(text: TourStrings.kindLabel(tour.kind), systemImage: TourStrings.kindSymbol(tour.kind))
                Text(tour.title.resolved(for: locale))
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.al.ink)
                Text(TourStrings.stopCount(tour.stopCount))
                    .font(.subheadline)
                    .foregroundStyle(Color.al.inkSecondary)
                if tour.isFixture {
                    FixtureLabel()
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward")
                .foregroundStyle(Color.al.inkSecondary)
                .accessibilityHidden(true)
        }
        .frame(minHeight: HitArea.minimum)
        .alCard()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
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
