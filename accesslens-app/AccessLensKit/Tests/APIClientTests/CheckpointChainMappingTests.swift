import Domain
import Foundation
import Testing
@testable import APIClient

/// `getPlaceChain` (P05-T06). Handwritten bodies follow `@accesslens/contracts` `chain.ts`.
struct CheckpointChainMappingTests {
    static let place = "0193a1b2-0000-7000-8000-00000000b001"
    static let entrance = "0193a1b2-0000-7000-8000-00000000c001"
    static let lobby = "0193a1b2-0000-7000-8000-00000000c002"

    static func checkpoint(_ id: String, _ type: String, _ name: String) -> String {
        #"{"id":"\#(id)","placeId":"\#(place)","type":"\#(type)","name":"\#(name)","floorId":null,"isPrimaryEntrance":false,"onMainRoute":true,"location":null,"locationAccuracyM":null,"status":"active","isFixture":false}"#
    }

    @Test func mapsStepsViaFactsAndUnreached() async throws {
        let fact = #"{"checkpointId":"\#(Self.lobby)","key":"steps.count","featureType":"stairs","state":"known","value":3,"unit":null,"uncertainty":null,"tier":2,"lastObservedAt":"2026-11-27T21:00:00.000Z","observationIds":[],"notes":[]}"#
        let body = """
        {"placeId":"\(Self.place)","startCheckpointId":"\(Self.entrance)","steps":[
          {"position":1,"checkpoint":\(Self.checkpoint(Self.entrance, "entrance", "Main")),"floorLabel":"Ground","facts":[],"via":null},
          {"position":2,"checkpoint":\(Self.checkpoint(Self.lobby, "lobby", "Lobby")),"floorLabel":null,"facts":[\(fact)],
           "via":{"connectionId":"0193a1b2-0000-7000-8000-00000000f001","fromCheckpointId":"\(Self.entrance)","mode":"platform_lift"}}],
         "unreached":[{"checkpoint":\(Self.checkpoint("0193a1b2-0000-7000-8000-00000000c003", "room", "Store")),"floorLabel":null,"facts":[]}],
         "isFixture":false,"factsAsOf":"2026-11-27T22:00:00.000Z"}
        """
        let (client, _) = LensMappingTests.client(["getPlaceChain": .init(status: 200, body: Data(body.utf8))])
        let chain = try await LiveCheckpointChainService(client: client).chain(placeID: UUID(uuidString: Self.place)!)
        #expect(chain.startCheckpointID == UUID(uuidString: Self.entrance))
        #expect(chain.steps.map(\.position) == [1, 2])
        #expect(chain.steps[0].via == nil && chain.steps[0].item.floorLabel == "Ground")
        #expect(chain.steps[1].via?.mode == .platformLift)
        #expect(chain.steps[1].via?.fromCheckpointID == UUID(uuidString: Self.entrance))
        #expect(chain.steps[1].item.facts.first?.value == .number(3))
        #expect(chain.unreached.map(\.checkpoint.name) == ["Store"])
        #expect(chain.hasLinks)
    }

    @Test func notFound() async throws {
        let (client, _) = LensMappingTests.client(["getPlaceChain": .init(status: 404, contentType: "application/problem+json", body: LensMappingTests.problem(404, "not_found"))])
        await #expect(throws: DomainError.notFound) {
            _ = try await LiveCheckpointChainService(client: client).chain(placeID: UUID())
        }
    }
}
