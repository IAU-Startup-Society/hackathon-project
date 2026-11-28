import CoreGraphics
import Domain
import Foundation
import Testing
import UIKit
@testable import TourFeature

/// The simulator may run in Turkish; UI strings follow the module bundle's language, author text the given locale.
let uiIsTurkish = Bundle.module.preferredLocalizations.first == "tr"
func L(_ en: String, _ tr: String) -> String { uiIsTurkish ? tr : en }

// MARK: - Coordinate conversion (09 §6.2)

@Suite("Aspect-fit and anchor conversion")
struct TourImageGeometryTests {
    let landscape = CGSize(width: 1600, height: 1200) // 4:3
    let portrait = CGSize(width: 1200, height: 1600) // 3:4

    @Test("Landscape image in a portrait container: full width, letterboxed top and bottom")
    func landscapeInPortrait() {
        let rect = TourImageGeometry.aspectFitRect(imageSize: landscape, in: CGSize(width: 390, height: 600))
        #expect(rect.width == 390)
        #expect(abs(rect.height - 292.5) < 0.001)
        #expect(rect.minX == 0)
        #expect(abs(rect.minY - (600 - 292.5) / 2) < 0.001)
    }

    @Test("Landscape image in a landscape container that is wider than the image: full height, bars left and right")
    func landscapeInWideLandscape() {
        let rect = TourImageGeometry.aspectFitRect(imageSize: landscape, in: CGSize(width: 844, height: 300))
        #expect(rect.height == 300)
        #expect(rect.width == 400)
        #expect(rect.minX == 222)
        #expect(rect.minY == 0)
    }

    @Test("Portrait image (taller than the container's ratio) in portrait and landscape containers")
    func portraitImage() {
        let tall = TourImageGeometry.aspectFitRect(imageSize: portrait, in: CGSize(width: 390, height: 400))
        #expect(tall.height == 400)
        #expect(tall.width == 300)
        #expect(tall.minX == 45)
        let rotated = TourImageGeometry.aspectFitRect(imageSize: portrait, in: CGSize(width: 844, height: 390))
        #expect(rotated.height == 390)
        #expect(abs(rotated.width - 292.5) < 0.001)
        #expect(abs(rotated.midX - 422) < 0.001)
    }

    @Test("Same image, rotated device: the same anchor lands at the same image position")
    func rotationKeepsImagePosition() throws {
        let anchor = CGPoint(x: 0.3, y: 0.82)
        for container in [CGSize(width: 390, height: 640), CGSize(width: 844, height: 300)] {
            let fitted = TourImageGeometry.aspectFitRect(imageSize: landscape, in: container)
            let point = TourImageGeometry.viewPoint(normalized: anchor, in: fitted)
            #expect(fitted.contains(point))
            let back = try #require(TourImageGeometry.normalizedPoint(viewPoint: point, in: fitted))
            #expect(abs(back.x - anchor.x) < 1e-9 && abs(back.y - anchor.y) < 1e-9)
        }
    }

    @Test("Normalised → view → normalised round-trips across a grid of anchors and containers")
    func roundTrip() throws {
        let containers = [CGSize(width: 320, height: 480), CGSize(width: 1024, height: 300), CGSize(width: 500, height: 500)]
        for image in [landscape, portrait, CGSize(width: 4096, height: 2048)] {
            for container in containers {
                let fitted = TourImageGeometry.aspectFitRect(imageSize: image, in: container)
                #expect(abs(fitted.width / fitted.height - image.width / image.height) < 1e-9, "aspect ratio kept")
                #expect(fitted.width <= container.width + 1e-9 && fitted.height <= container.height + 1e-9)
                for x in stride(from: 0.0, through: 1.0, by: 0.25) {
                    for y in stride(from: 0.0, through: 1.0, by: 0.25) {
                        let view = TourImageGeometry.viewPoint(normalized: CGPoint(x: x, y: y), in: fitted)
                        let back = try #require(TourImageGeometry.normalizedPoint(viewPoint: view, in: fitted))
                        #expect(abs(back.x - x) < 1e-9 && abs(back.y - y) < 1e-9)
                    }
                }
            }
        }
    }

    @Test("Corners map to the fitted rect's corners; taps in the letterbox bars are outside the image")
    func cornersAndLetterbox() {
        let fitted = TourImageGeometry.aspectFitRect(imageSize: landscape, in: CGSize(width: 390, height: 600))
        #expect(TourImageGeometry.viewPoint(normalized: .zero, in: fitted) == CGPoint(x: fitted.minX, y: fitted.minY))
        #expect(TourImageGeometry.viewPoint(normalized: CGPoint(x: 1, y: 1), in: fitted) == CGPoint(x: fitted.maxX, y: fitted.maxY))
        #expect(TourImageGeometry.normalizedPoint(viewPoint: CGPoint(x: 100, y: 10), in: fitted) == nil)
        #expect(TourImageGeometry.normalizedPoint(viewPoint: CGPoint(x: 100, y: 595), in: fitted) == nil)
    }

    @Test("Out-of-range anchors are clamped; empty sizes give an empty rect")
    func degenerate() {
        let fitted = CGRect(x: 10, y: 20, width: 100, height: 50)
        #expect(TourImageGeometry.viewPoint(normalized: CGPoint(x: -1, y: 2), in: fitted) == CGPoint(x: 10, y: 70))
        #expect(TourImageGeometry.aspectFitRect(imageSize: .zero, in: CGSize(width: 10, height: 10)) == .zero)
        #expect(TourImageGeometry.aspectFitRect(imageSize: landscape, in: .zero) == .zero)
    }

    @Test("A 44 pt target at the image edge is moved fully inside the stage")
    func clamping() {
        let bounds = CGRect(x: 0, y: 0, width: 390, height: 300)
        let size = CGSize(width: 44, height: 44)
        #expect(TourImageGeometry.clampedCenter(CGPoint(x: 0, y: 0), elementSize: size, in: bounds) == CGPoint(x: 22, y: 22))
        #expect(TourImageGeometry.clampedCenter(CGPoint(x: 390, y: 300), elementSize: size, in: bounds) == CGPoint(x: 368, y: 278))
        #expect(TourImageGeometry.clampedCenter(CGPoint(x: 200, y: 150), elementSize: size, in: bounds) == CGPoint(x: 200, y: 150))
    }
}

// MARK: - LocalizedText

@Suite("LocalizedText")
struct LocalizedTextTests {
    let text = LocalizedText(en: "To the corridor", tr: "Koridora")

    @Test("Turkish locales get tr; everything else gets en", arguments: [
        ("tr", "Koridora"), ("tr_TR", "Koridora"), ("tr-CY", "Koridora"),
        ("en", "To the corridor"), ("en_US", "To the corridor"), ("de_DE", "To the corridor"), ("ar", "To the corridor"),
    ])
    func resolution(identifier: String, expected: String) {
        #expect(text.resolved(for: Locale(identifier: identifier)) == expected)
    }
}

// MARK: - Text tour content

@Suite("Text tour content")
struct TextTourContentTests {
    let locale = Locale(identifier: "en_US")
    let tour = FixtureTours.walkthrough

    @Test("Every node, hotspot and exit is present, in server order")
    func completeAndOrdered() {
        let content = TextTourContent.build(tour, locale: locale)
        #expect(content.stops.map(\.id) == tour.nodes.map(\.id))
        for (stop, node) in zip(content.stops, tour.nodes) {
            #expect(stop.points.map(\.id) == node.hotspots.map(\.id))
            #expect(stop.exits.map(\.id) == node.links.map(\.id))
            #expect(stop.exits.map(\.toNodeID) == node.links.map(\.toNodeID))
            #expect(stop.heading == node.caption.en)
        }
        #expect(content.isFixture)
        #expect(content.title == tour.title.en)
    }

    @Test("Stops carry position, floor and checkpoint; points carry facts, tier and date; exits name their target")
    func details() throws {
        let content = TextTourContent.build(tour, locale: locale)
        let first = try #require(content.stops.first)
        #expect(first.position == L("Stop 1 of 3", "Durak 1 / 3"))
        #expect(first.floor == L("Floor: Ground floor", "Kat: Ground floor"))
        #expect(first.checkpoint == L("Checkpoint: Main entrance", "Nokta: Main entrance"))
        let door = first.points[0]
        #expect(door.title == L("Door", "Kapı"))
        #expect(door.kindLine == nil)
        #expect(door.facts == [L("Manual swing door", "Elle açılan kapı")])
        #expect(door.tier == L("Confirmed by the contributor", "Katkıda bulunan kişi doğruladı"))
        #expect(door.observedDate?.hasPrefix(L("Observed ", "Gözlem tarihi: ")) == true)
        #expect(door.isFixture)
        let stairs = first.points[1]
        #expect(stairs.facts == [L("2 steps visible", "2 basamak görünüyor"), L("Left handrail: present", "Sol tırabzan: var"), L("Right handrail: none", "Sağ tırabzan: yok")])
        #expect(stairs.tier == L("Not confirmed yet", "Henüz doğrulanmadı"))
        #expect(first.exits.map(\.line) == [L("To the lobby → stop 2: Sample lobby", "To the lobby → 2. durak: Sample lobby")])

        let lobby = content.stops[1]
        #expect(lobby.points[0].title == "Bench")
        #expect(lobby.points[0].kindLine == L("Seating", "Oturma yeri"), "author label shown with the feature name")
        #expect(lobby.points[1].kindLine == L("Information point", "Bilgi noktası"))
        #expect(lobby.points[1].tier == nil)
    }

    @Test("Text never calls a link or route accessible, step-free or passable (09 §6.4)")
    func noTraversabilityClaims() {
        for locale in [Locale(identifier: "en"), Locale(identifier: "tr")] {
            let content = TextTourContent.build(tour, locale: locale)
            let lines = content.stops.flatMap { $0.exits.map(\.line) } + [TourStrings.linksDisclaimer]
            for line in lines {
                let lower = line.lowercased()
                for word in ["accessible", "step-free", "passable", "wheelchair", "erişilebilir", "basamaksız"] {
                    #expect(!lower.contains(word), "\(line)")
                }
            }
        }
    }

    @Test("Turkish locale resolves author text")
    func turkish() {
        let content = TextTourContent.build(tour, locale: Locale(identifier: "tr_TR"))
        #expect(content.stops.map(\.heading) == ["Örnek giriş", "Örnek lobi", "Örnek koridor"])
        #expect(content.stops[1].points[0].title == "Bank")
    }

    @Test("Human-only observation attributes (step-free route, lift status, survey) become facts")
    func humanOnlyAttributes() {
        let facts = TourStrings.facts(.init(stepFreeRoute: "yes", via: "ramp", status: "out_of_service", levelCount: 1, seatingAbsent: true))
        #expect(facts == [
            L("Step-free route: yes, via ramp", "Basamaksız geçiş: var (rampa)"),
            L("Out of service when observed", "Gözlem sırasında çalışmıyordu"),
            L("1 level", "1 kat"),
            L("No seating found", "Oturma yeri bulunamadı"),
        ])
        #expect(TourStrings.facts(.init(stepFreeRoute: "no", via: "ramp")) == [L("Step-free route: no", "Basamaksız geçiş: yok")])
    }

    @Test("Unknown attribute codes are skipped, not guessed")
    func unknownCodes() {
        let facts = TourStrings.facts(.init(handrailLeft: "maybe", doorOperation: "teleporter", condition: "wet"))
        #expect(facts == [L("Surface looks wet", "Zemin ıslak görünüyor")])
    }
}

// MARK: - Fixture tour

@Suite("Fixture tour")
struct FixtureTourTests {
    let tour = FixtureTours.walkthrough

    @Test("Labelled fixture with ≥ 3 stops, links forward and back, observation and info hotspots")
    func shape() throws {
        #expect(tour.isFixture)
        #expect(tour.kind == .photoWalkthrough)
        #expect(tour.placeID == FixtureData.fixturePlaceID)
        #expect(tour.nodes.count >= 3)
        #expect(tour.nodes.allSatisfy { $0.image.isSample })
        #expect(tour.nodes.allSatisfy { (1...2).contains($0.hotspots.filter { $0.kind == .observation }.count) })
        let infoHotspots: [Hotspot] = tour.nodes.flatMap(\.hotspots).filter { $0.kind == HotspotKind.info }
        #expect(infoHotspots.count == 1)
        let observations = tour.nodes.flatMap(\.hotspots).compactMap(\.observation)
        #expect(observations.allSatisfy { $0.isFixture && $0.publicationState == "published" })
        // Every link target exists, and every forward link has a way back.
        for node in tour.nodes {
            for link in node.links {
                let target = try #require(tour.node(id: link.toNodeID))
                #expect(target.links.contains { $0.toNodeID == node.id }, "no way back from \(target.caption.en)")
            }
        }
        for (index, node) in tour.nodes.enumerated() {
            #expect(node.summary.stopNumber == index + 1)
            #expect(node.summary.stopCount == tour.nodes.count)
            #expect(node.summary.exitCount == node.links.count)
        }
    }

    @Test("The fake lists the fixture tour for the fixture place only")
    func fakeService() async throws {
        let service = FakeToursService()
        let list = try await service.tours(placeID: FixtureData.fixturePlaceID)
        #expect(list.map(\.id) == [FixtureTours.tourID])
        #expect(list.first?.stopCount == 3)
        #expect(list.first?.isFixture == true)
        #expect(try await service.tours(placeID: UUID()).isEmpty)
        await #expect(throws: DomainError.notFound) { try await service.tour(id: UUID()) }
    }
}

// MARK: - Viewer model

/// Scripted image loader.
final class StubImageLoader: TourImageLoading, @unchecked Sendable {
    private let lock = NSLock()
    private var results: [Result<Data, any Error>]
    private(set) var requested: [URL] = []

    init(_ results: [Result<Data, any Error>]) { self.results = results }

    func imageData(at url: URL) async throws -> Data {
        let result: Result<Data, any Error> = lock.withLock {
            requested.append(url)
            return results.isEmpty ? .failure(TourImageError.failed) : results.removeFirst()
        }
        return try result.get()
    }

    static let png: Data = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 3)).pngData { context in
        UIColor.gray.setFill()
        context.fill(CGRect(x: 0, y: 0, width: 4, height: 3))
    }
}

@MainActor
@Suite("Tour viewer model")
struct TourViewerModelTests {
    @Test("Loads the fixture tour at its start node and follows every link")
    func navigation() async throws {
        let model = TourViewerModel(tourID: FixtureTours.tourID, service: FakeToursService())
        await model.load()
        let tour = try #require(model.tour)
        #expect(model.currentNodeID == tour.startNodeID)
        #expect(model.imagePhase == .sample(index: 0))

        var visited: Set<UUID> = [tour.startNodeID!]
        var queue = [tour.startNodeID!]
        while let id = queue.popLast() {
            let node = try #require(tour.node(id: id))
            for link in node.links {
                #expect(model.show(nodeID: node.id))
                #expect(model.follow(link))
                #expect(model.currentNodeID == link.toNodeID)
                if visited.insert(link.toNodeID).inserted { queue.append(link.toNodeID) }
            }
        }
        #expect(visited.count == tour.nodes.count, "every stop is reachable by link buttons")
        #expect(!model.follow(TourLink(id: UUID(), toNodeID: UUID(), label: .init(en: "x", tr: "x"), anchor: .image(x: 0, y: 0))))
    }

    @Test("A failing tour load shows the error state")
    func loadFailure() async {
        let model = TourViewerModel(tourID: FixtureTours.tourID, service: FakeToursService(behavior: .fail(.offline)))
        await model.load()
        #expect(model.state == .failed(.offline))
    }

    @Test("An expired image URL (403/404) re-fetches the tour once, then shows Retry; Retry fetches again")
    func imageRefreshOnce() async throws {
        let remote = Self.remoteTour()
        let service = FakeToursService(tours: [remote])
        let loader = StubImageLoader([.failure(TourImageError.expiredOrMissing), .failure(TourImageError.expiredOrMissing), .success(StubImageLoader.png)])
        let model = TourViewerModel(tourID: remote.id, service: service, imageLoader: loader)
        await model.load()
        #expect(model.imagePhase == .failed)
        #expect(await service.requestedTourIDs.count == 2, "one automatic refresh for fresh signed URLs")
        #expect(loader.requested.count == 2)

        await model.retryImage()
        guard case .loaded = model.imagePhase else {
            Issue.record("expected the image after Retry, got \(model.imagePhase)")
            return
        }
        #expect(await service.requestedTourIDs.count == 3)
    }

    @Test("A non-expiry image failure shows Retry without re-fetching the tour")
    func imageFailure() async {
        let remote = Self.remoteTour()
        let service = FakeToursService(tours: [remote])
        let model = TourViewerModel(tourID: remote.id, service: service, imageLoader: StubImageLoader([.failure(TourImageError.failed)]))
        await model.load()
        #expect(model.imagePhase == .failed)
        #expect(await service.requestedTourIDs.count == 1)
    }

    static func remoteTour() -> TourDetail {
        var tour = FixtureTours.walkthrough
        tour.id = UUID()
        tour.nodes = tour.nodes.map { node in
            var node = node
            node.image = .remote(url: URL(string: "https://media.example.test/\(node.id).jpg")!, width: 1600, height: 1200, expiresAt: nil)
            return node
        }
        return tour
    }
}

// MARK: - Localization

@Suite("Tour strings")
struct TourStringsTests {
    @Test("Turkish translations ship in the module catalog")
    func turkishCatalog() throws {
        let path = try #require(Bundle.module.path(forResource: "tr", ofType: "lproj"))
        let tr = try #require(Bundle(path: path))
        #expect(tr.localizedString(forKey: "Photo walkthrough", value: nil, table: nil) == "Fotoğraflı tur")
        #expect(tr.localizedString(forKey: "Text tour", value: nil, table: nil) == "Metin turu")
        #expect(tr.localizedString(forKey: "Community observation, not an official inspection", value: nil, table: nil)
            == "Topluluk gözlemi, resmî denetim değildir")
        #expect(tr.localizedString(forKey: "Sample image", value: nil, table: nil) == "Örnek görüntü")
    }

    @Test("Labels in the UI language")
    func english() {
        #expect(TourStrings.kindLabel(.photoWalkthrough) == L("Photo walkthrough", "Fotoğraflı tur"))
        #expect(TourStrings.kindLabel(.panorama360) == L("360° tour", "360° tur"))
        #expect(TourStrings.stopTitle(FixtureTours.walkthrough.nodes[1], locale: Locale(identifier: "en")) == L("Stop 2 of 3 · Sample lobby", "Durak 2 / 3 · Sample lobby"))
        #expect(TourStrings.linkButton("To the corridor") == "To the corridor →")
        #expect(TourStrings.stopCount(1) == L("1 stop", "1 durak"))
        #expect(TourStrings.stopCount(3) == L("3 stops", "3 durak"))
    }
}

@Suite("Marker overlap (redesign)")
struct MarkerOverlapTests {
    @Test("A marker that would cover an already placed one moves clear of it and stays on the stage")
    func movesClear() {
        let bounds = CGRect(x: 0, y: 0, width: 390, height: 600)
        let placed = [CGRect(x: 150, y: 280, width: 200, height: 44)]
        let size = CGSize(width: 120, height: 44)
        let center = AnchoredLayout.avoidingOverlap(CGPoint(x: 200, y: 300), size: size, placed: placed, in: bounds)
        let frame = CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height)
        #expect(!frame.intersects(placed[0].insetBy(dx: 2, dy: 2)))
        #expect(bounds.contains(frame))
    }

    @Test("A marker with room keeps its position")
    func keepsPosition() {
        let center = AnchoredLayout.avoidingOverlap(
            CGPoint(x: 100, y: 100), size: CGSize(width: 80, height: 44),
            placed: [CGRect(x: 250, y: 400, width: 80, height: 44)], in: CGRect(x: 0, y: 0, width: 390, height: 600)
        )
        #expect(center == CGPoint(x: 100, y: 100))
    }
}
