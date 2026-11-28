import DesignSystem
import Domain
import SwiftUI

/// Current barrier reports of the place: polled every 30 s while visible and on pull-to-refresh. Contributors get
/// Confirm / Mark resolved / Reject.
struct ReportsView: View {
    @Bindable var model: RouteFlowModel
    @State private var showForm = false
    @State private var busy: UUID?
    @State private var message: String?

    var body: some View {
        List {
            Section {
                Text(RouteText.reportsExplanation)
                    .font(.subheadline)
                    .foregroundStyle(Color.al.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Toggle(RouteText.includeClosed, isOn: $model.includeClosedReports)
                    .frame(minHeight: HitArea.minimum)
                Button {
                    showForm = true
                } label: {
                    Label(RouteText.reportProblem, systemImage: "exclamationmark.bubble")
                }
                .frame(minHeight: HitArea.minimum)
                .accessibilityIdentifier("newReport")
                if let message {
                    Text(message).font(.subheadline).foregroundStyle(Color.al.ink)
                }
                if model.isContributor {
                    Text(RouteText.reviewHint).font(.footnote).foregroundStyle(Color.al.inkSecondary)
                }
            }
            Section {
                if let error = model.reportsError {
                    Text(RouteText.reportsFailed + " " + RouteText.error(error))
                        .foregroundStyle(ColorToken.statusBarrier.color)
                }
                let items = model.reports?.items ?? []
                if model.reports != nil, items.isEmpty {
                    Text(RouteText.noReports).foregroundStyle(Color.al.inkSecondary)
                } else if model.reports == nil, model.reportsError == nil {
                    ProgressView().frame(maxWidth: .infinity, minHeight: HitArea.minimum)
                }
                ForEach(items) { report in
                    row(report)
                }
            } footer: {
                if let updated = model.reportsUpdatedAt {
                    Text(RouteText.updated(updated.routeTimestamp))
                }
            }
        }
        .navigationTitle(RouteText.reportsTitle)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await model.refreshReports() }
        .task { await model.loadAccess() }
        .task { await model.pollReports() }
        .sheet(isPresented: $showForm) {
            ReportFormView(model: model, initialTarget: nil)
        }
    }

    private func row(_ report: BarrierReport) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(RouteText.category(report.category))
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.al.ink)
                Spacer(minLength: Spacing.xs)
                if report.isTest { TestReportLabel() }
            }
            Text(RoutePresentation.location(report, graph: model.graph))
                .font(.subheadline)
                .foregroundStyle(Color.al.ink)
            ReportStateBadge(state: report.state)
            Group {
                Text(RouteText.reportedAt(report.reportedAt.routeTimestamp))
                if let confirmed = report.confirmedAt { Text(RouteText.confirmedAt(confirmed.routeTimestamp)) }
                if let resolved = report.resolvedAt { Text(RouteText.resolvedAt(resolved.routeTimestamp)) }
                if report.corroborations > 0 { Text(RouteText.corroborations(report.corroborations)) }
                if report.reportedByMe { Text(RouteText.yourReport) }
                if let note = report.note { Text(RouteText.note(note)) }
            }
            .font(.footnote)
            .foregroundStyle(Color.al.inkSecondary)
            if model.isContributor, report.state.isOpen {
                reviewButtons(report)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, Spacing.xxs)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("report-\(report.id.uuidString.lowercased())")
    }

    private func reviewButtons(_ report: BarrierReport) -> some View {
        ViewThatFits {
            HStack(spacing: Spacing.xs) { buttons(report) }
            VStack(spacing: Spacing.xs) { buttons(report) }
        }
        .disabled(busy != nil)
    }

    @ViewBuilder
    private func buttons(_ report: BarrierReport) -> some View {
        if report.state != .confirmed {
            Button(RouteText.confirm) { review(report, .confirm) }.buttonStyle(.routeSecondary)
        }
        Button(RouteText.resolve) { review(report, .resolve) }.buttonStyle(.routeSecondary)
        Button(RouteText.reject) { review(report, .reject) }.buttonStyle(.routeSecondary)
    }

    private func review(_ report: BarrierReport, _ action: BarrierReportReviewAction) {
        busy = report.id
        Task {
            defer { busy = nil }
            do {
                _ = try await model.review(report.id, action: action)
                message = RouteText.reviewed(action)
            } catch let error as DomainError {
                message = RouteText.error(error)
            } catch {
                message = RouteText.error(.server(code: "internal_error", retryable: true, requestId: nil))
            }
            if let message { AccessibilityNotification.Announcement(message).post() }
        }
    }
}
