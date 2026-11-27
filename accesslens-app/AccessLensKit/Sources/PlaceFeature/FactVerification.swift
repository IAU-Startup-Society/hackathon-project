import DesignSystem
import Domain
import Foundation
import Observation
import SwiftUI

/// "Still accurate" / "This is wrong" on general facts (P03-T11, 04 §5.4 actions, 08 §6.2/§6.4). Contributors only;
/// the verdict goes to every observation behind the fact. The page says only what the API recorded — never that a
/// fact is now "verified".
@MainActor
@Observable
public final class FactVerificationModel {
    public enum Access: Equatable, Sendable {
        /// Role not known yet (or `GET /v1/me` failed): nothing is offered.
        case unknown
        case guest
        case contributor
    }

    /// What happened to one fact's verdict, in the order shown to the person.
    public enum Outcome: Equatable, Sendable {
        case recorded(VerificationVerdict)
        /// 409: the same verdict was already given.
        case alreadySaid
        /// 403 for a contributor: their own observation or one from their own scan.
        case ownReport
        /// 403 for a non-contributor.
        case onlyContributors
        /// 404: the observation is gone (or not published).
        case notAvailable
        case offline
        case failed
    }

    public enum RowState: Equatable, Sendable {
        case idle
        case sending
        case done(Outcome)
    }

    /// Most observations a single fact's verdict is sent to.
    static let maxObservationsPerFact = 10

    public private(set) var access: Access = .unknown
    public private(set) var states: [String: RowState] = [:]

    @ObservationIgnored private let service: any ObservationFactsService
    @ObservationIgnored private let announce: @MainActor (String) -> Void

    public init(service: any ObservationFactsService, announce: @escaping @MainActor (String) -> Void = { _ in }) {
        self.service = service
        self.announce = announce
    }

    /// Fresh role from `GET /v1/me` (an invite redeemed in the capture flow shows up here).
    public func loadAccess() async {
        do {
            let user = try await service.currentUser()
            access = user.role.isContributor ? .contributor : .guest
        } catch {
            access = .unknown
        }
    }

    /// Stable id of a fact on the page (checkpoint + key).
    public nonisolated static func factID(_ fact: PlaceFact) -> String {
        "\(fact.checkpointID?.uuidString ?? "place")|\(fact.key)"
    }

    public func state(_ fact: PlaceFact) -> RowState { states[Self.factID(fact)] ?? .idle }

    /// Actions are offered to contributors on database facts with observations behind them. Demo fixture facts
    /// have no real observations to verify.
    public func canVerify(_ fact: PlaceFact, in detail: PlaceDetail) -> Bool {
        access == .contributor && !fact.observationIDs.isEmpty && detail.sources?.fromFixture != true
    }

    /// Sends `verdict` for each observation behind `fact`. One success is enough to say "recorded"; otherwise the
    /// most specific reason is shown.
    @discardableResult
    public func send(_ verdict: VerificationVerdict, comment: String? = nil, for fact: PlaceFact) async -> Outcome {
        let id = Self.factID(fact)
        guard states[id] != .sending else { return .failed }
        states[id] = .sending
        var outcomes: [Outcome] = []
        for observationID in fact.observationIDs.prefix(Self.maxObservationsPerFact) {
            do {
                _ = try await service.verify(observationID: observationID, NewVerification(verdict: verdict, comment: comment))
                outcomes.append(.recorded(verdict))
            } catch {
                outcomes.append(outcome(for: error))
            }
        }
        let result = Self.combine(outcomes)
        states[id] = .done(result)
        announce(VerifyText.message(result))
        return result
    }

    /// Clears a shown result (e.g. after the page reloaded).
    public func reset(_ fact: PlaceFact) { states[Self.factID(fact)] = nil }

    private func outcome(for error: any Error) -> Outcome {
        guard let domain = error as? DomainError else { return .failed }
        switch domain {
        case .offline, .unreachable, .notConnected: return .offline
        case .notFound: return .notAvailable
        case .server(let code, _, _) where code == "conflict": return .alreadySaid
        case let e where e.isForbidden: return access == .contributor ? .ownReport : .onlyContributors
        default: return .failed
        }
    }

    static func combine(_ outcomes: [Outcome]) -> Outcome {
        let order: [Outcome] = [.alreadySaid, .ownReport, .onlyContributors, .notAvailable, .offline, .failed]
        if let recorded = outcomes.first(where: { if case .recorded = $0 { true } else { false } }) { return recorded }
        return order.first(where: outcomes.contains) ?? .failed
    }
}

// MARK: - Text

enum VerifyText {
    static func message(_ outcome: FactVerificationModel.Outcome) -> String {
        switch outcome {
        case .recorded: String(localized: "Thanks — recorded.", bundle: .module)
        case .alreadySaid: String(localized: "You already said this.", bundle: .module)
        case .ownReport: String(localized: "You can't verify your own report.", bundle: .module)
        case .onlyContributors: String(localized: "Only contributors can confirm or correct facts.", bundle: .module)
        case .notAvailable: String(localized: "This report isn't available any more.", bundle: .module)
        case .offline: String(localized: "You're offline. Check your connection and try again.", bundle: .module)
        case .failed: String(localized: "That didn't work. Try again.", bundle: .module)
        }
    }

    static func symbol(_ outcome: FactVerificationModel.Outcome) -> String {
        switch outcome {
        case .recorded: "checkmark.circle"
        case .alreadySaid: "info.circle"
        default: "exclamationmark.circle"
        }
    }
}

// MARK: - Views

/// The two actions under a fact, and the result of the last one.
struct FactVerifyBar: View {
    let fact: PlaceFact
    let model: FactVerificationModel
    let onRecorded: () async -> Void
    @State private var disputePresented = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let state = model.state(fact)
        let label = FactText.label(fact.key)
        VStack(alignment: .leading, spacing: Spacing.xs) {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
                : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.s))
            layout {
                Button {
                    Task {
                        if case .recorded = await model.send(.confirm, for: fact) { await onRecorded() }
                    }
                } label: {
                    Label { Text("Still accurate", bundle: .module) } icon: { Image(systemName: "checkmark") }
                        .frame(minHeight: HitArea.minimum)
                }
                .accessibilityLabel(Text("Still accurate: \(label)", bundle: .module))
                .accessibilityHint(Text("Records that you checked this on site and it is still true.", bundle: .module))
                Button {
                    disputePresented = true
                } label: {
                    Label { Text("This is wrong", bundle: .module) } icon: { Image(systemName: "exclamationmark.bubble") }
                        .frame(minHeight: HitArea.minimum)
                }
                .accessibilityLabel(Text("This is wrong: \(label)", bundle: .module))
                .accessibilityHint(Text("Report that this is wrong or no longer true.", bundle: .module))
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.bordered)
            .tint(Color.al.brand)
            .disabled(state == .sending)
            switch state {
            case .idle: EmptyView()
            case .sending:
                ProgressView { Text("Sending…", bundle: .module) }
                    .font(.footnote)
            case .done(let outcome):
                Label { Text(VerifyText.message(outcome)) } icon: { Image(systemName: VerifyText.symbol(outcome)) }
                    .font(.footnote)
                    .foregroundStyle(Color.al.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("fact.verifyResult")
            }
        }
        .sheet(isPresented: $disputePresented) {
            DisputeSheet(factLabel: label, factValue: FactText.value(fact)) { verdict, comment in
                if case .recorded = await model.send(verdict, comment: comment, for: fact) { await onRecorded() }
            }
        }
    }
}

/// "This is wrong" / "No longer true" with an optional comment.
struct DisputeSheet: View {
    let factLabel: String
    let factValue: String
    let send: (VerificationVerdict, String?) async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var verdict: VerificationVerdict = .dispute
    @State private var comment = ""
    @State private var sending = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text(verbatim: factLabel).font(.headline)
                        Text(verbatim: factValue).foregroundStyle(Color.al.inkSecondary)
                    }
                    .accessibilityElement(children: .combine)
                }
                Section {
                    Picker(selection: $verdict) {
                        Text("This is wrong", bundle: .module).tag(VerificationVerdict.dispute)
                        Text("No longer true", bundle: .module).tag(VerificationVerdict.outdated)
                    } label: {
                        Text("What's the problem?", bundle: .module)
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text("What's the problem?", bundle: .module)
                } footer: {
                    Text(verdict == .dispute
                         ? String(localized: "It isn't like this on site.", bundle: .module)
                         : String(localized: "It was like this, but it has changed.", bundle: .module))
                }
                Section {
                    TextField(text: $comment, axis: .vertical) {
                        Text("What did you see? (optional)", bundle: .module)
                    }
                    .lineLimit(3...6)
                } footer: {
                    Text("Don't include names or other personal details.", bundle: .module)
                }
            }
            .navigationTitle(Text("Report a problem", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("Cancel", bundle: .module) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        sending = true
                        Task {
                            await send(verdict, comment)
                            sending = false
                            dismiss()
                        }
                    } label: {
                        Text("Send", bundle: .module)
                    }
                    .disabled(sending)
                }
            }
        }
    }
}

/// Explains who can verify, under the facts.
struct VerificationNote: View {
    let access: FactVerificationModel.Access
    let detail: PlaceDetail

    var body: some View {
        if let text {
            Label { Text(text) } icon: { Image(systemName: "person.badge.shield.checkmark") }
                .font(.footnote)
                .foregroundStyle(Color.al.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var text: String? {
        guard !(detail.facts ?? []).isEmpty else { return nil }
        switch access {
        case .unknown: return nil
        case .guest: return String(localized: "Contributors can confirm or correct these facts after checking on site.", bundle: .module)
        case .contributor:
            return detail.sources?.fromFixture == true
                ? String(localized: "These are demo facts, so they can't be confirmed or corrected.", bundle: .module)
                : nil
        }
    }
}
