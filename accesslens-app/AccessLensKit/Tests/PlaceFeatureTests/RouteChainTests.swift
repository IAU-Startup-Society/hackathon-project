import Domain
import Foundation
import Testing
@testable import PlaceFeature

/// P05-T06: "Route through the building" text — order, how each step is linked, key facts, unlinked spots.
struct RouteChainTests {
    static let entrance = Checkpoint(id: UUID(), type: .entrance, name: "Main entrance", isPrimaryEntrance: true, isFixture: false)
    static let lobby = Checkpoint(id: UUID(), type: .lobby, name: "Lobby", isFixture: false)
    static let side = Checkpoint(id: UUID(), type: .room, name: "Side room", isFixture: false)
    static let lift = Checkpoint(id: UUID(), type: .elevator, name: "Lift", isFixture: false)

    static func fact(_ key: String, _ value: FactValue) -> PlaceFact {
        PlaceFact(checkpointID: lobby.id, key: key, featureType: "door", value: value)
    }

    static let chain = CheckpointChain(
        placeID: UUID(), startCheckpointID: entrance.id,
        steps: [
            ChainStep(position: 1, item: ChainCheckpoint(checkpoint: entrance, floorLabel: "Ground")),
            ChainStep(
                position: 2,
                item: ChainCheckpoint(checkpoint: lobby, facts: [fact("steps.count", .number(3)), fact("ramp.present", .bool(true)), fact("elevator.present", .bool(true)), fact("seating.present", .bool(false))]),
                via: .init(connectionID: UUID(), fromCheckpointID: entrance.id, mode: .door)
            ),
            ChainStep(position: 3, item: ChainCheckpoint(checkpoint: side), via: .init(connectionID: UUID(), fromCheckpointID: entrance.id, mode: .stairs)),
            ChainStep(position: 4, item: ChainCheckpoint(checkpoint: lift), via: .init(connectionID: UUID(), fromCheckpointID: side.id, mode: .notSure)),
        ],
        unreached: [ChainCheckpoint(checkpoint: Checkpoint(id: UUID(), type: .room, name: "Store", isFixture: false))],
        isFixture: false
    )

    /// Same lookup as the code, in the test run's locale (the simulator may be Turkish).
    static func text(_ key: String.LocalizationValue) -> String { String(localized: key, bundle: SuitabilityText.bundle) }

    @Test func linkLinesNameTheEarlierStepOnlyWhenItIsNotThePreviousOne() {
        let lines = Self.chain.steps.map { ChainText.linkLine($0, in: Self.chain) }
        #expect(lines[0] == Self.text("Start"))
        #expect(lines[1] == Self.text("Linked by \(ChainText.modeName(.door))"))
        #expect(lines[2] == Self.text("Linked from \("Main entrance") by \(ChainText.modeName(.stairs))"))
        #expect(lines[3] == Self.text("Linked by \(ChainText.modeName(.notSure))"))
        #expect(lines[2]!.contains("Main entrance"))
        #expect(Set(lines).count == 4)
    }

    @Test func titlesFactsAndUnreached() {
        #expect(ChainText.title(Self.chain.steps[0]) == Self.text("\("Main entrance") · Floor: \("Ground")"))
        #expect(ChainText.title(Self.chain.steps[1]) == "Lobby")
        let facts = ChainText.factLines(Self.chain.steps[1].item)
        #expect(facts.count == ChainText.maxFacts + 1)
        #expect(facts.first == "\(FactText.label("steps.count")): \(FactText.value(Self.fact("steps.count", .number(3))))")
        #expect(facts.last == Self.text("and \(1) more in Access details"))
        #expect(ChainText.factLines(Self.chain.steps[0].item) == [Self.text("No facts recorded here yet")])
        #expect(ChainText.unreachedLine(Self.chain) == Self.text("Not linked yet: \("Store")"))
    }

    @Test func turkishKeys() throws {
        let trPath = try #require(SuitabilityText.bundle.path(forResource: "tr", ofType: "lproj"))
        let dict = try #require(NSDictionary(contentsOfFile: (trPath as NSString).appendingPathComponent("Localizable.strings")) as? [String: String])
        for key in ["Route through the building", "Links only record how spots are connected, not whether a route is usable.", "Start",
                    "Linked by %@", "Linked from %@ by %@", "Not linked yet: %@", "elevator", "%@ · Floor: %@"] {
            #expect(dict[key] != nil, "missing tr: \(key)")
        }
        #expect(dict["Route through the building"] == "Bina içindeki sıra")
    }

    @Test func modeNamesNeverClaimUsability() {
        for mode in ConnectionMode.allCases {
            let name = ChainText.modeName(mode).lowercased()
            #expect(!name.contains("accessible") && !name.contains("step-free") && !name.isEmpty)
        }
    }

    @Test func fakeServiceAndHasLinks() async throws {
        let service = FakeCheckpointChainService(chains: [Self.chain])
        #expect(try await service.chain(placeID: Self.chain.placeID).steps.count == 4)
        let empty = try await service.chain(placeID: UUID())
        #expect(!empty.hasLinks && empty.steps.isEmpty)
        await service.setFailure(.notFound)
        await #expect(throws: DomainError.notFound) { _ = try await service.chain(placeID: Self.chain.placeID) }
    }
}
