import Foundation
import Testing
@testable import Domain

@Suite("Domain enums")
struct DecodingTests {
    @Test("Open enums round-trip their raw value")
    func openEnumRoundTrip() throws {
        let values: [PlaceCategory] = [.foodDrink, .transportHub, .unknown("x_y")]
        let data = try JSONEncoder().encode(values)
        #expect(String(decoding: data, as: UTF8.self) == #"["food_drink","transport_hub","x_y"]"#)
        let decoded = try JSONDecoder().decode([PlaceCategory].self, from: data)
        #expect(decoded == values)
        #expect(CheckpointType.make(rawValue: "seating_area") == .seatingArea)
        #expect(SuitabilityStatus.make(rawValue: "MEETS_MUST_HAVES_WITH_GAPS") == .meetsMustHavesWithGaps)
        #expect(UserRole.make(rawValue: "contributor") == .contributor)
    }
}

@Suite("Bounding box")
struct BoundingBoxTests {
    @Test("Query value is minLon,minLat,maxLon,maxLat (longitude first)")
    func queryOrder() {
        let box = BoundingBox(minLon: 28.97, minLat: 41.0, maxLon: 29.01, maxLat: 41.03)
        #expect(box.queryValue == "28.97,41,29.01,41.03")
        #expect(BoundingBox(queryValue: box.queryValue) == box)
        // Small values must not use exponent notation (the API pattern only accepts plain decimals).
        #expect(BoundingBox(minLon: -0.00001, minLat: 0, maxLon: 0.0005, maxLat: 1).queryValue == "-0.00001,0,0.0005,1")
    }

    @Test("Rejects swapped or out-of-range values", arguments: ["41.0,28.97,41.03", "29.01,41.0,28.97,41.03", "0,95,1,96", "a,b,c,d"])
    func rejectsInvalid(_ value: String) {
        #expect(BoundingBox(queryValue: value) == nil)
    }
}

@Suite("Tokens")
struct TokenPairTests {
    @Test("Access token counts as expired within the leeway")
    func expiry() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let pair = TokenPair(accessToken: "a", accessTokenExpiresAt: now.addingTimeInterval(20), refreshToken: "r")
        #expect(pair.isAccessTokenExpired(now: now))
        #expect(!pair.isAccessTokenExpired(now: now, leeway: 0))
    }
}

@Suite("Fixtures")
struct FixtureTests {
    @Test("Every built-in sample is labelled as a fixture")
    func fixturesAreLabelled() async throws {
        let listLabelled = FixtureData.placeList.items.allSatisfy { $0.isFixture }
        let detailsLabelled = FixtureData.details.allSatisfy { $0.isFixture && $0.checkpoints.allSatisfy { $0.isFixture } }
        #expect(listLabelled)
        #expect(detailsLabelled)
        let service = FakePlacesService()
        let detail = try await service.place(id: FixtureData.fixturePlaceID)
        #expect(detail.isFixture)
        await #expect(throws: DomainError.notFound) { try await service.place(id: UUID()) }
    }
}
