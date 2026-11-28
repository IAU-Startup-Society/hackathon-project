import Domain
import Foundation
import Observation

/// State of AccessPath for one place: the published graph, current reports (polled), the planner selection and the
/// last route result. Shared by the entry card and every pushed screen, so going back keeps the plan.
@MainActor
@Observable
public final class RouteFlowModel {
    public enum GraphState: Equatable {
        case loading
        /// No published graph (404): the entry card is hidden entirely.
        case unavailable
        case failed(DomainError)
        case loaded(IndoorGraph)
    }

    public enum PlanState: Equatable {
        case idle
        case planning
        case failed(DomainError)
        case planned
    }

    /// Default polling interval while a screen showing conditions is visible.
    public nonisolated static let pollInterval: Duration = .seconds(30)

    public let placeID: UUID
    public private(set) var graphState: GraphState = .loading
    public private(set) var reports: BarrierReportList?
    public private(set) var reportsError: DomainError?
    public private(set) var reportsUpdatedAt: Date?
    public var includeClosedReports = false {
        didSet { if oldValue != includeClosedReports { Task { await refreshReports() } } }
    }

    public var fromID: UUID?
    public var toID: UUID?
    public private(set) var planState: PlanState = .idle
    public private(set) var result: RouteResult?
    /// Name of the profile the result was planned for (nil = no profile).
    public private(set) var plannedProfileName: String?
    public private(set) var isContributor = false

    @ObservationIgnored private let service: any IndoorService
    @ObservationIgnored private var lastProfile: NeedsProfileBody?

    public init(placeID: UUID, service: any IndoorService) {
        self.placeID = placeID
        self.service = service
    }

    public var graph: IndoorGraph? {
        if case .loaded(let graph) = graphState { return graph }
        return nil
    }

    /// Open reports (reported, confirmed, stale) — the "Current conditions" count.
    public var openReportCount: Int { reports?.openItems.count ?? 0 }

    /// The reports changed since the route was planned: offer "Conditions changed — re-check route".
    public var conditionsChanged: Bool {
        guard let result, let reports, planState == .planned else { return false }
        return reports.revision != result.reportsRevision
    }

    public var canPlan: Bool { fromID != nil && toID != nil && planState != .planning }

    // MARK: Loading

    /// Graph, then reports and role. A 404 hides AccessPath for this place.
    public func load() async {
        if graph == nil { graphState = .loading }
        do {
            let graph = try await service.graph(placeID: placeID)
            graphState = .loaded(graph)
            if fromID == nil { fromID = graph.nodes.first(where: \.isPrimaryEntrance)?.id }
        } catch DomainError.notFound {
            graphState = .unavailable
            return
        } catch let error as DomainError {
            if graph == nil { graphState = .failed(error) }
            return
        } catch {
            if graph == nil { graphState = .failed(.server(code: "internal_error", retryable: true, requestId: nil)) }
            return
        }
        await refreshReports()
        await loadAccess()
    }

    /// Fresh role (an invite redeemed elsewhere shows up here).
    public func loadAccess() async {
        isContributor = (try? await service.currentUser())?.role.isContributor ?? false
    }

    /// Fetches the reports once. Returns true when the revision changed.
    @discardableResult
    public func refreshReports() async -> Bool {
        guard graph != nil else { return false }
        do {
            let list = try await service.reports(placeID: placeID, includeClosed: includeClosedReports)
            let changed = reports?.revision != list.revision
            reports = list
            reportsError = nil
            reportsUpdatedAt = list.asOf
            return changed
        } catch let error as DomainError {
            reportsError = error
            return false
        } catch {
            reportsError = .server(code: "internal_error", retryable: true, requestId: nil)
            return false
        }
    }

    /// Polls the reports every `interval` until the calling task is cancelled (the screen disappears).
    public func pollReports(every interval: Duration = RouteFlowModel.pollInterval) async {
        while !Task.isCancelled {
            await refreshReports()
            do { try await Task.sleep(for: interval) } catch { return }
        }
    }

    // MARK: Planning

    public func swap() {
        (fromID, toID) = (toID, fromID)
    }

    /// Plans from `fromID` to `toID` for `profile` (nil = no profile: an empty body, only closures and unknown links
    /// are checked). Returns whether a result is available.
    @discardableResult
    public func plan(profile: StoredProfile?) async -> Bool {
        guard let from = fromID, let to = toID else { return false }
        let body = profile?.body ?? NeedsProfileBody()
        lastProfile = body
        plannedProfileName = profile?.name
        planState = .planning
        do {
            result = try await service.planRoute(placeID: placeID, from: from, to: to, profile: body)
            planState = .planned
            // Make sure the comparison base is fresh.
            if reports == nil { await refreshReports() }
            return true
        } catch let error as DomainError {
            planState = .failed(error)
        } catch {
            planState = .failed(.server(code: "internal_error", retryable: true, requestId: nil))
        }
        return false
    }

    /// "Conditions changed — re-check route": the same request with the same profile.
    @discardableResult
    public func replan() async -> Bool {
        guard let from = fromID, let to = toID, let body = lastProfile else { return false }
        planState = .planning
        do {
            async let route = service.planRoute(placeID: placeID, from: from, to: to, profile: body)
            await refreshReports()
            result = try await route
            planState = .planned
            return true
        } catch let error as DomainError {
            planState = .failed(error)
        } catch {
            planState = .failed(.server(code: "internal_error", retryable: true, requestId: nil))
        }
        return false
    }

    /// Plans a new route from where the user actually is (navigation: "Plan a new route from here").
    @discardableResult
    public func replan(from checkpointID: UUID, profile: StoredProfile?) async -> Bool {
        fromID = checkpointID
        return await plan(profile: profile)
    }

    // MARK: Presentation helpers

    public var instructionSteps: [StepDisplay] {
        guard let result else { return [] }
        return RoutePresentation.instructionSteps(result, graph: graph)
    }

    public func node(_ id: UUID?) -> IndoorNode? { id.flatMap { graph?.node($0) } }

    // MARK: Reports

    public func submit(_ report: NewBarrierReport) async throws -> CreatedBarrierReport {
        let created = try await service.createReport(placeID: placeID, report)
        await refreshReports()
        return created
    }

    public func review(_ reportID: UUID, action: BarrierReportReviewAction) async throws -> BarrierReport {
        let updated = try await service.reviewReport(id: reportID, action: action)
        await refreshReports()
        return updated
    }
}
