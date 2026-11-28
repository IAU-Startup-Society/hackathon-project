import Domain
import Foundation

/// Indoor graph, routes and reports (contracts `indoor.ts`): Domain request → generated DTO, and raw response body →
/// Domain.
///
/// Responses are decoded from the captured raw body into the Domain types (their coding keys follow the API JSON)
/// rather than from the generated types: the route engine adds `RouteReason` / detail codes over time and a strict
/// generated enum would fail on a value newer than this app, while the Domain types are open enums.
extension Mapping {
    static func indoorDecode<T: Decodable>(_ type: T.Type, from data: Data?, operation: String) throws -> T {
        guard let data else { throw DomainError.decoding("\(operation): empty body") }
        do {
            return try APIJSON.makeDecoder().decode(T.self, from: data)
        } catch {
            throw DomainError.decoding("\(operation): \(error)")
        }
    }

    static func indoorGraph(_ data: Data?) throws -> IndoorGraph { try indoorDecode(IndoorGraph.self, from: data, operation: "getPlaceGraph") }
    static func routeResult(_ data: Data?) throws -> RouteResult { try indoorDecode(RouteResult.self, from: data, operation: "planRoute") }
    static func reportList(_ data: Data?) throws -> BarrierReportList { try indoorDecode(BarrierReportList.self, from: data, operation: "listPlaceReports") }
    static func createdReport(_ data: Data?) throws -> CreatedBarrierReport {
        try indoorDecode(CreatedBarrierReport.self, from: data, operation: "createPlaceReport")
    }
    static func barrierReport(_ data: Data?) throws -> BarrierReport { try indoorDecode(BarrierReport.self, from: data, operation: "reviewReport") }

    static func planRouteDTO(from: UUID, to: UUID, profile: NeedsProfileBody) throws -> Components.Schemas.PlanRouteRequest {
        Components.Schemas.PlanRouteRequest(fromCheckpointId: id(from), toCheckpointId: id(to), profile: try self.profile(profile))
    }

    static func createReportDTO(_ report: NewBarrierReport) throws -> Components.Schemas.CreateReportRequest {
        guard let category = Components.Schemas.ReportCategory(rawValue: report.category.rawValue) else {
            throw DomainError.server(code: "validation_failed", retryable: false, requestId: nil)
        }
        var checkpointID: String?
        var connectionID: String?
        switch report.target {
        case .checkpoint(let value): checkpointID = id(value)
        case .connection(let value): connectionID = id(value)
        }
        return Components.Schemas.CreateReportRequest(
            checkpointId: checkpointID, connectionId: connectionID, category: category, note: report.note, isTest: report.isTest
        )
    }

    static func reviewReportDTO(_ action: BarrierReportReviewAction) -> Components.Schemas.ReviewReportRequest {
        let payload: Components.Schemas.ReviewReportRequest.ActionPayload = switch action {
        case .confirm: .confirm
        case .resolve: .resolve
        case .reject: .reject
        }
        return Components.Schemas.ReviewReportRequest(action: payload)
    }
}
