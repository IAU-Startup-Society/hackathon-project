import Domain
import Foundation
import Testing
@testable import CaptureFeature

/// P04-T11: optional "From here you can reach…" step after the checkpoint.
@MainActor
struct ConnectStepTests {
    static let lobby = Checkpoint(id: UUID(), type: .lobby, name: "Lobby", isFixture: false)
    static let stairs = Checkpoint(id: UUID(), type: .stairs, name: "Stairs down", isFixture: false)
    static let place = PlaceDetail(
        id: UUID(), name: "Test Building", category: .education, location: Coordinate(lat: 40.989583, lon: 28.796667),
        checkpoints: [lobby, stairs], isFixture: false
    )

    func makeModel(user: CurrentUser, connections: FakeConnectionsService?) async throws -> CaptureFlowModel {
        let lens = FakeLensService(role: user.role)
        let scan = try await lens.createScan(NewScan(deviceTier: .photoOnly, appVersion: "0.2.0"))
        let model = CaptureFlowModel(
            draft: CaptureDraft(scanId: scan.id), capture: FakeCaptureService(user: user, places: [Self.place]), lens: lens,
            location: FakeLocationProvider(.fix(LocationFix(coordinate: Self.place.location, accuracyM: 10))), connections: connections
        )
        await model.start()
        await model.choosePlace(id: Self.place.id)
        return model
    }

    @Test func contributorsGetTheStepAndCanAddALinkThenContinue() async throws {
        let service = FakeConnectionsService(role: .contributor, places: [Self.place])
        let model = try await makeModel(user: LensFixtures.demoContributor, connections: service)
        model.chooseCheckpoint(Self.lobby)
        #expect(model.path == [.checkpoint, .connect])
        #expect(model.connectTargets.map(\.id) == [Self.stairs.id])
        #expect(await model.addConnection(to: Self.stairs, mode: .stairs, direction: .bothWays))
        let sent = try #require(await service.created.first)
        #expect(sent.fromCheckpointID == Self.lobby.id && sent.toCheckpointID == Self.stairs.id && sent.isBidirectional)
        #expect(model.connectionsHere.count == 1)
        // The same link again: a plain message, nothing new.
        #expect(!(await model.addConnection(to: Self.stairs, mode: .stairs, direction: .bothWays)))
        #expect(model.connectError != nil)
        model.finishConnect()
        #expect(model.path.last == .publish)
        #expect(model.connectError == nil)
    }

    @Test func oneWayTowardsHereSwapsTheEnds() async throws {
        let service = FakeConnectionsService(role: .contributor, places: [Self.place])
        let model = try await makeModel(user: LensFixtures.demoContributor, connections: service)
        model.chooseCheckpoint(Self.lobby)
        #expect(await model.addConnection(to: Self.stairs, mode: .escalator, direction: .toHereOnly))
        let sent = try #require(await service.created.first)
        #expect(sent.fromCheckpointID == Self.stairs.id && sent.toCheckpointID == Self.lobby.id && !sent.isBidirectional)
        #expect(sent.mode == .escalator)
    }

    @Test func guestsAndPlacesWithoutOtherCheckpointsSkipStraightToPublish() async throws {
        let guest = try await makeModel(user: LensFixtures.demoUser, connections: FakeConnectionsService(role: .viewer, places: [Self.place]))
        guest.chooseCheckpoint(Self.lobby)
        #expect(guest.path == [.checkpoint, .publish])

        let noService = try await makeModel(user: LensFixtures.demoContributor, connections: nil)
        noService.chooseCheckpoint(Self.lobby)
        #expect(noService.path == [.checkpoint, .publish])
    }

    @Test func contractModeForNotSureIsUnknown() {
        #expect(ConnectionMode.notSure.rawValue == "unknown")
        #expect(ConnectionMode.make(rawValue: "unknown") == .notSure)
        #expect(ConnectionMode.make(rawValue: "zipline") == .unknown("zipline"))
        #expect(Set(ConnectText.modes.map(ConnectText.mode)).count == ConnectText.modes.count)
    }
}
