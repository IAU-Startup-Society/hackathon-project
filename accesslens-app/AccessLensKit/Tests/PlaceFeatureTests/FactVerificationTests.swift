import Domain
import Foundation
import Testing
@testable import PlaceFeature

/// P03-T11: "Still accurate" / "This is wrong" on place facts.
@MainActor
struct FactVerificationTests {
    static let observation = UUID()
    static let fact = PlaceFact(checkpointID: UUID(), key: "door.clear_width_cm", featureType: "door", value: .number(90), unit: .cm, tier: 2, observationIDs: [observation])
    static let realPlace = PlaceDetail(
        id: UUID(), name: "Real", category: .education, location: Coordinate(lat: 41, lon: 28.8), floors: [], checkpoints: [], isFixture: false,
        facts: [fact], sources: PlaceSources(communityObservations: 1, venueDeclaredObservations: 0, fromFixture: false)
    )

    func model(_ service: FakeObservationFactsService) async -> FactVerificationModel {
        let m = FactVerificationModel(service: service)
        await m.loadAccess()
        return m
    }

    @Test func guestsGetNoActions() async {
        let m = await model(FakeObservationFactsService(user: LensFixtures.demoUser))
        #expect(m.access == .guest)
        #expect(!m.canVerify(Self.fact, in: Self.realPlace))
    }

    @Test func contributorsConfirmOnceThenHearTheyAlreadySaidIt() async {
        let service = FakeObservationFactsService(user: LensFixtures.demoContributor)
        let m = await model(service)
        #expect(m.canVerify(Self.fact, in: Self.realPlace))
        #expect(await m.send(.confirm, for: Self.fact) == .recorded(.confirm))
        #expect(m.state(Self.fact) == .done(.recorded(.confirm)))
        #expect(await m.send(.confirm, for: Self.fact) == .alreadySaid)
        #expect(await m.send(.dispute, comment: "  It is narrower  ", for: Self.fact) == .recorded(.dispute))
        let sent = await service.verifications
        #expect(sent.count == 3)
        #expect(sent.allSatisfy { $0.0 == Self.observation })
        #expect(sent.last?.1.comment == "It is narrower")
    }

    @Test func ownReportsAndMissingObservationsAreExplained() async {
        let service = FakeObservationFactsService(
            user: LensFixtures.demoContributor,
            observations: [Self.observation: .init(featureType: .door, isPublished: true, isOwn: true)]
        )
        let m = await model(service)
        #expect(await m.send(.confirm, for: Self.fact) == .ownReport)
        await service.setObservation(Self.observation, .init(featureType: .door, isPublished: false, isOwn: false))
        #expect(await m.send(.outdated, for: Self.fact) == .notAvailable)
    }

    @Test func oneSuccessIsEnoughWhenAFactHasSeveralObservations() async {
        let own = UUID(), other = UUID()
        let service = FakeObservationFactsService(
            user: LensFixtures.demoContributor,
            observations: [own: .init(featureType: .door, isPublished: true, isOwn: true), other: .init(featureType: .door, isPublished: true, isOwn: false)]
        )
        var fact = Self.fact
        fact.observationIDs = [own, other]
        let m = await model(service)
        #expect(await m.send(.confirm, for: fact) == .recorded(.confirm))
    }

    @Test func demoFixtureFactsCannotBeVerified() async {
        let m = await model(FakeObservationFactsService(user: LensFixtures.demoContributor))
        var detail = Self.realPlace
        detail.sources?.fromFixture = true
        #expect(!m.canVerify(Self.fact, in: detail))
        var noObservations = Self.fact
        noObservations.observationIDs = []
        #expect(!m.canVerify(noObservations, in: Self.realPlace))
    }

    @Test func outcomesHaveTheirOwnMessages() {
        let outcomes: [FactVerificationModel.Outcome] = [.recorded(.confirm), .alreadySaid, .ownReport, .onlyContributors, .notAvailable, .offline, .failed]
        #expect(Set(outcomes.map(VerifyText.message)).count == outcomes.count)
    }
}
