import Domain
import Foundation
import Testing
@testable import APIClient

/// Measurements, verifications and connections over the contract (07 §4.5, §4.7). Handwritten bodies follow
/// `@accesslens/contracts` `facts.ts` / `capture.ts`.
struct ObservationFactsMappingTests {
    static let observationID = UUID(uuidString: "0193a1b2-0000-7000-8000-00000000a001")!
    static let placeID = UUID(uuidString: "0193a1b2-0000-7000-8000-00000000b001")!
    static let lobby = UUID(uuidString: "0193a1b2-0000-7000-8000-00000000c001")!
    static let stairs = UUID(uuidString: "0193a1b2-0000-7000-8000-00000000c002")!

    func json(_ data: Data?) throws -> [String: Any] {
        let data = try #require(data)
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func measurementRequestAndResponse() async throws {
        let body = Data(#"{"id":"0193a1b2-0000-7000-8000-00000000d001","observationId":"0193a1b2-0000-7000-8000-00000000a001","quantity":"clear_width","value":88.5,"unit":"cm","method":"visual_estimate","uncertainty":null,"measuredAt":"2026-11-27T21:00:00.000Z","usedForResults":false}"#.utf8)
        let (client, transport) = LensMappingTests.client(["createMeasurement": .init(status: 201, body: body)])
        let m = try await LiveObservationFactsService(client: client).addMeasurement(
            observationID: Self.observationID,
            NewMeasurement(quantity: .clearWidth, value: 88.5, unit: .cm, method: .visualEstimate, note: "  ")
        )
        let sent = try json(transport.lastBody)
        #expect(sent["quantity"] as? String == "clear_width")
        #expect(sent["unit"] as? String == "cm")
        #expect(sent["method"] as? String == "visual_estimate")
        #expect(sent["value"] as? Double == 88.5)
        #expect(sent["note"] == nil && sent["uncertainty"] == nil)
        #expect(m.observationID == Self.observationID)
        #expect(m.quantity == .clearWidth && m.method == .visualEstimate)
        #expect(m.uncertainty == nil && !m.usedForResults)
    }

    @Test func verificationAndItsErrors() async throws {
        let ok = Data(#"{"id":"0193a1b2-0000-7000-8000-00000000e001","observationId":"0193a1b2-0000-7000-8000-00000000a001","verdict":"dispute","createdAt":"2026-11-27T21:00:00.000Z","verificationLevel":"contributor_confirmed"}"#.utf8)
        let (client, transport) = LensMappingTests.client(["createVerification": .init(status: 201, body: ok)])
        let receipt = try await LiveObservationFactsService(client: client).verify(observationID: Self.observationID, NewVerification(verdict: .dispute, comment: " Narrower "))
        let sent = try json(transport.lastBody)
        #expect(sent["verdict"] as? String == "dispute")
        #expect(sent["comment"] as? String == "Narrower")
        #expect(receipt.verdict == .dispute && receipt.verificationLevel == .contributorConfirmed)

        for (status, code) in [(403, "forbidden"), (409, "conflict")] {
            let (c, _) = LensMappingTests.client(["createVerification": .init(status: status, contentType: "application/problem+json", body: LensMappingTests.problem(status, code))])
            await #expect(throws: DomainError.server(code: code, retryable: false, requestId: "r-1")) {
                _ = try await LiveObservationFactsService(client: c).verify(observationID: Self.observationID, NewVerification(verdict: .confirm))
            }
        }
    }

    @Test func connectionsListAndCreate() async throws {
        let item = #"{"id":"0193a1b2-0000-7000-8000-00000000f001","placeId":"0193a1b2-0000-7000-8000-00000000b001","fromCheckpointId":"0193a1b2-0000-7000-8000-00000000c002","toCheckpointId":"0193a1b2-0000-7000-8000-00000000c001","mode":"unknown","isBidirectional":false,"note":null}"#
        let (client, transport) = LensMappingTests.client([
            "createConnection": .init(status: 201, body: Data(item.utf8)),
            "listConnections": .init(status: 200, body: Data(#"{"items":[\#(item)]}"#.utf8)),
        ])
        let service = LiveConnectionsService(client: client)
        let created = try await service.createConnection(
            placeID: Self.placeID, NewConnection(here: Self.lobby, other: Self.stairs, mode: .notSure, direction: .toHereOnly)
        )
        let sent = try json(transport.lastBody)
        #expect(sent["fromCheckpointId"] as? String == Self.stairs.uuidString.lowercased())
        #expect(sent["toCheckpointId"] as? String == Self.lobby.uuidString.lowercased())
        #expect(sent["mode"] as? String == "unknown")
        #expect(sent["isBidirectional"] as? Bool == false)
        #expect(created.mode == .notSure && !created.isBidirectional)
        #expect(created.otherEnd(from: Self.lobby) == Self.stairs)
        let listed = try await service.connections(placeID: Self.placeID)
        #expect(listed == [created])
    }
}
