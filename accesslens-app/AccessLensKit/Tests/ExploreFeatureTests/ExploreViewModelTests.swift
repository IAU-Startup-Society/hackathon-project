import Domain
import Foundation
import Testing
@testable import ExploreFeature

@MainActor
@Suite("Explore view model")
struct ExploreViewModelTests {
    let area = BoundingBox(minLon: 28.79, minLat: 40.98, maxLon: 28.80, maxLat: 40.99)
    var wheelchair: NeedsProfileBody { ProfileTemplate.template(.manualWheelchair).makeBody() }

    @Test("With an active profile the viewport goes to the personalised query, and pins carry a status")
    func personalised() async {
        let places = FakePlacesService()
        let suitability = FakeSuitabilityService()
        let model = ExploreViewModel(placesService: places, suitabilityService: suitability)
        await model.load(area: area, profile: wheelchair)
        #expect(await suitability.queriedProfiles == [wheelchair])
        #expect(await places.requestedAreas.isEmpty)
        #expect(model.isPersonalized)
        #expect(model.places.first?.suitability?.status == .cannotConfirm)
        #expect(model.places.first?.suitability?.lead?.requirementID == .r03)
    }

    @Test("Without a profile the plain list is used for the same area")
    func noProfile() async {
        let places = FakePlacesService()
        let suitability = FakeSuitabilityService()
        let model = ExploreViewModel(placesService: places, suitabilityService: suitability)
        await model.load(area: area, profile: nil)
        #expect(await places.requestedAreas == [area])
        #expect(await suitability.queriedProfiles.isEmpty)
        #expect(!model.isPersonalized)
        #expect(model.places == FixtureData.placeList.items)
        #expect(model.places.first?.suitability == nil)
    }

    @Test("An error keeps the last results and sets the banner; Retry recovers")
    func errorKeepsResults() async {
        let suitability = FakeSuitabilityService()
        let model = ExploreViewModel(placesService: FakePlacesService(), suitabilityService: suitability)
        await model.load(area: area, profile: wheelchair)
        let before = model.places
        #expect(!before.isEmpty)

        await suitability.setBehavior(.fail(.offline))
        await model.load(area: area, profile: wheelchair)
        #expect(model.error == .offline)
        #expect(model.places == before)

        await suitability.setBehavior(.succeed)
        await model.retry()
        #expect(model.error == nil)
        #expect(model.places == before)
    }

    @Test("First load failing gives an error with no places")
    func firstLoadFails() async {
        let model = ExploreViewModel(placesService: FakePlacesService(behavior: .fail(.unreachable)), suitabilityService: FakeSuitabilityService())
        await model.load(area: area, profile: nil)
        #expect(model.hasLoaded)
        #expect(model.error == .unreachable)
        #expect(model.places.isEmpty)
    }

    @Test("At most 200 pins; more is reported as truncated")
    func pinLimit() async {
        let many = (0..<250).map { i in
            PlaceSummary(id: UUID(), name: "P\(i)", category: .other, location: Coordinate(lat: 40.98, lon: 28.79), isFixture: true)
        }
        let model = ExploreViewModel(placesService: FakePlacesService(behavior: .succeed(PlaceList(items: many))), suitabilityService: FakeSuitabilityService())
        await model.load(area: area, profile: nil)
        #expect(model.places.count == ExploreViewModel.pinLimit)
        #expect(model.truncated)
    }

    @Test("List order: by distance with a location, by name without")
    func sorting() {
        let near = PlaceSummary(id: UUID(), name: "Zeta", category: .other, location: Coordinate(lat: 40.9896, lon: 28.7967), isFixture: false)
        let far = PlaceSummary(id: UUID(), name: "Alpha", category: .other, location: Coordinate(lat: 41.05, lon: 28.9), isFixture: false)
        #expect(ExploreViewModel.sorted([far, near], from: Coordinate(lat: 40.989583, lon: 28.796667)).map(\.name) == ["Zeta", "Alpha"])
        #expect(ExploreViewModel.sorted([near, far], from: nil).map(\.name) == ["Alpha", "Zeta"])
    }

    @Test("Search returns matches and clearing removes them")
    func search() async {
        let model = ExploreViewModel(placesService: FakePlacesService(), suitabilityService: FakeSuitabilityService())
        await model.search("fixture", near: nil)
        #expect(model.searchResults?.map(\.id) == [FixtureData.fixturePlaceID])
        await model.search("nothing like this", near: nil)
        #expect(model.searchResults == [])
        model.clearSearch()
        #expect(model.searchResults == nil)
    }

    @Test("Lead line and VoiceOver label are built from codes")
    func text() {
        let lead = SuitabilityLead(requirementID: .r03, state: .unknown, reason: .noMeasurement)
        let line = ExploreText.lead(lead)
        #expect(line.contains(ExploreText.requirement(.r03)))
        #expect(line.contains(ExploreText.reasonShort(.noMeasurement)))
        var place = FixtureData.fixturePlace
        place.suitability = SuitabilitySummary(status: .cannotConfirm, lead: lead)
        let label = ExploreText.accessibilityLabel(for: place, status: "STATUS")
        #expect(label.hasPrefix("\(place.name). STATUS. "))
        #expect(label.contains(line))
        for reason in ReasonCode.allCases {
            #expect(ExploreText.reasonShort(reason) != ExploreText.reasonShort(.unknown("X")), "\(reason.rawValue)")
        }
    }
}
