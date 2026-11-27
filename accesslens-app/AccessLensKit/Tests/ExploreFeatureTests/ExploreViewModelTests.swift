import Domain
import Testing
@testable import ExploreFeature

@MainActor
@Suite("Explore view model")
struct ExploreViewModelTests {
    let area = BoundingBox(minLon: 28.5, minLat: 40.8, maxLon: 29.5, maxLat: 41.3)

    @Test("Loaded state with fixture places, and the requested area is passed through")
    func loaded() async {
        let service = FakePlacesService()
        let model = ExploreViewModel(service: service, area: area)
        await model.load()
        #expect(model.state == .loaded(FixtureData.placeList.items, truncated: false))
        #expect(await service.requestedAreas == [area])
    }

    @Test("Empty list gives the empty state")
    func empty() async {
        let model = ExploreViewModel(service: FakePlacesService(behavior: .succeed(PlaceList(items: []))), area: area)
        await model.load()
        #expect(model.state == .empty)
    }

    @Test("Failure gives the error state, and Retry recovers")
    func errorThenRetry() async {
        let service = FakePlacesService(behavior: .fail(.offline))
        let model = ExploreViewModel(service: service, area: area)
        await model.load()
        #expect(model.state == .failed(.offline))
        await service.setBehavior(.succeed(FixtureData.placeList))
        await model.load()
        #expect(model.state == .loaded(FixtureData.placeList.items, truncated: false))
    }
}
