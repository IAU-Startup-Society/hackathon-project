import Domain
import Foundation
import Testing
@testable import APIClient

/// Indoor graph, routes and reports (contracts `indoor.ts`). `*.recorded.json` bodies were recorded from the local API
/// (2026-11-28); `*.handwritten.json` follow the contract and add enum values newer than this app.
struct IndoorMappingTests {
    static let place = UUID(uuidString: "53a2e98a-904e-8936-8ce6-27fb669542fa")!

    static func service(_ replies: [String: LensStubTransport.Reply]) -> (LiveIndoorService, LensStubTransport) {
        let (client, transport) = LensMappingTests.client(replies)
        return (LiveIndoorService(client: client), transport)
    }

    @Test func graphFromRecording() async throws {
        let (service, _) = Self.service(["getPlaceGraph": .init(status: 200, body: try Recorded.data("indoor-graph.recorded"))])
        let graph = try await service.graph(placeID: Self.place)
        #expect(graph.geometry == "schematic")
        #expect(graph.version == 1)
        #expect(graph.nodes.count == 8)
        #expect(graph.edges.count == 2)
        #expect(graph.edges.allSatisfy { $0.mode == .stairs && $0.isBidirectional && $0.lengthM == nil })
        #expect(graph.coverage.isolatedCheckpoints == 4)
        #expect(graph.floorGroups.map(\.level) == [0, -1, -2])
        #expect(!graph.isFixture)
    }

    @Test func graphNotFoundIsDomainNotFound() async throws {
        let (service, _) = Self.service(["getPlaceGraph": .init(status: 404, contentType: "application/problem+json",
                                                                 body: LensMappingTests.problem(404, "not_found"))])
        await #expect(throws: DomainError.notFound) { _ = try await service.graph(placeID: Self.place) }
    }

    @Test func noCompatibleRouteFromRecording() async throws {
        let (service, transport) = Self.service(["planRoute": .init(status: 200, body: try Recorded.data("indoor-route-no-compatible.recorded"))])
        let profile = NeedsProfileBody(parameters: ProfileParameters(maxSteps: 0, aidClearWidthCm: 80), settings: [.r01: .critical])
        let from = UUID(uuidString: "01a21e46-c5ff-7dc0-b4ff-189cbb067918")!
        let to = UUID(uuidString: "01a21e46-c602-72ff-9996-1a69f9cd8a20")!
        let result = try await service.planRoute(placeID: Self.place, from: from, to: to, profile: profile)
        #expect(result.status == .noCompatibleRoute)
        #expect(result.route == nil && result.alternative == nil)
        #expect(result.blockers.count == 1)
        #expect(result.blockers[0].reason == .stairsNotStepFree)
        #expect(result.blockers[0].state == .conflict && result.blockers[0].severity == .critical)
        #expect(result.blockers[0].unit == .count && result.blockers[0].limit == 0)
        #expect(result.blockedPath == [from, to])
        #expect(result.constraints.first?.factor == .steps && result.constraints.first?.importance == .critical)
        #expect(result.checkpoint(from)?.tourStop != nil)
        #expect(result.reportsRevision == "0")

        // The request carries the ids and the profile body (never stored by the server).
        let sent = try #require(transport.lastBody)
        let json = try #require(try JSONSerialization.jsonObject(with: sent) as? [String: Any])
        #expect(json["fromCheckpointId"] as? String == from.uuidString.lowercased())
        #expect(json["toCheckpointId"] as? String == to.uuidString.lowercased())
        let sentProfile = try #require(json["profile"] as? [String: Any])
        #expect((sentProfile["settings"] as? [String: String])?["R01"] == "critical")
    }

    @Test func routeToleratesNewerEnumValues() async throws {
        let (service, _) = Self.service(["planRoute": .init(status: 200, body: try Recorded.data("indoor-route-unknowns.handwritten"))])
        let result = try await service.planRoute(placeID: UUID(), from: UUID(), to: UUID(), profile: NeedsProfileBody())
        #expect(result.status == .verifiedRoute)
        let route = try #require(result.route)
        #expect(route.kind == .verified && route.lengthM == 14.2)
        #expect(route.steps[1].via?.mode == .elevator && route.steps[1].via?.reversed == true)
        let width = route.steps[1].assessments[0]
        #expect(width.value == .number(92.5) && width.limit == 80 && width.unit == .cm)
        #expect(width.observationIDs.count == 1 && width.measurementIDs.count == 1)
        #expect(route.steps[1].assessments[1].value == .text("closed_door"))
        #expect(route.steps[1].assessments[1].subject == .checkpoint)
        // The alternative stays separate and keeps values this app does not know.
        let alternative = try #require(result.alternative)
        #expect(alternative.kind == .withUnknowns)
        #expect(alternative.steps[1].via?.mode == .unknown("moving_walkway"))
        let future = alternative.steps[1].assessments[0]
        #expect(future.factor == .unknown("gradient_v2"))
        #expect(future.state == .unverified)
        #expect(future.reason.rawValue == "FUTURE_REASON_CODE")
        #expect(future.detail?.rawValue == "FUTURE_DETAIL")
        #expect(result.constraints[1].importance == nil) // unknown importance is dropped, not fatal
        #expect(result.checkpoints[1].type == .unknown("future_type"))
        #expect(result.checkpoints[1].tourStop?.tourID == UUID(uuidString: "0193a1b2-0000-7000-8000-0000000004f1"))
    }

    @Test func reportsListAndStates() async throws {
        let (service, transport) = Self.service(["listPlaceReports": .init(status: 200, body: try Recorded.data("indoor-reports.handwritten"))])
        let list = try await service.reports(placeID: Self.place, includeClosed: true)
        #expect(transport.lastOperation == "listPlaceReports")
        #expect(list.revision == "7")
        #expect(list.items.count == 2)
        let stale = list.items[0]
        #expect(stale.state == .stale && stale.state.isOpen)
        #expect(stale.isTest && stale.corroborations == 2)
        #expect(stale.connectionID != nil && stale.checkpointID == nil)
        #expect(stale.confirmedAt != nil) // RFC 3339 without fractional seconds
        let future = list.items[1]
        #expect(future.category == .unknown("future_category"))
        #expect(future.state == .unknown("future_state"))
        #expect(future.reportedByMe && future.note == "Boxes by the door")
        #expect(list.openItems.count == 2)
    }

    @Test func createReportSendsOneTargetAndTestFlag() async throws {
        let created = #"{"report":{"id":"0193a1b2-0000-7000-8000-0000000000f3","placeId":"\#(Self.place.uuidString.lowercased())","checkpointId":null,"connectionId":"0193a1b2-0000-7000-8000-00000000e001","category":"blocked_path","state":"reported","isTest":true,"note":"Boxes","reportedAt":"2026-11-28T09:00:00.000Z","confirmedAt":null,"resolvedAt":null,"recheckAfter":"2026-11-28T21:00:00.000Z","updatedAt":"2026-11-28T09:00:00.000Z","corroborations":0,"reportedByMe":true},"duplicate":false}"#
        let (service, transport) = Self.service(["createPlaceReport": .init(status: 201, body: Data(created.utf8))])
        let edge = UUID(uuidString: "0193a1b2-0000-7000-8000-00000000e001")!
        let result = try await service.createReport(
            placeID: Self.place, NewBarrierReport(target: .connection(edge), category: .blockedPath, note: " Boxes ", isTest: true)
        )
        #expect(!result.duplicate && result.report.state == .reported && result.report.isTest)
        let body = try #require(transport.lastBody)
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["connectionId"] as? String == edge.uuidString.lowercased())
        #expect(json["checkpointId"] == nil)
        #expect(json["category"] as? String == "blocked_path")
        #expect(json["note"] as? String == "Boxes")
        #expect(json["isTest"] as? Bool == true)
    }

    @Test func reviewForbiddenForViewers() async throws {
        let (service, transport) = Self.service(["reviewReport": .init(status: 403, contentType: "application/problem+json",
                                                                       body: LensMappingTests.problem(403, "forbidden"))])
        await #expect(throws: DomainError.server(code: "forbidden", retryable: false, requestId: "r-1")) {
            _ = try await service.reviewReport(id: UUID(), action: .confirm)
        }
        let body = try #require(transport.lastBody)
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["action"] as? String == "confirm")
    }
}
