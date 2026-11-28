import CoreGraphics
import Domain
import Foundation
import Testing
import UIKit
import simd
@testable import TourFeature

// MARK: - Projection (09 §6.2)

@Suite("360° projection")
struct PanoramaProjectionTests {
    /// Portrait phone stage: the field of view spans the width (the shorter side).
    let portrait = CGSize(width: 390, height: 700)
    let square = CGSize(width: 500, height: 500)

    func near(_ a: CGFloat, _ b: CGFloat, _ tolerance: CGFloat = 1e-6) -> Bool { abs(a - b) < tolerance }

    @Test("An anchor straight ahead lands at the screen centre, for any camera direction")
    func straightAhead() throws {
        for (yaw, pitch) in [(0.0, 0.0), (90.0, 0.0), (-135.0, 30.0), (180.0, -60.0)] {
            let camera = PanoramaCamera(yawDeg: yaw, pitchDeg: pitch, fieldOfViewDeg: 75)
            let point = try #require(PanoramaGeometry.project(yawDeg: yaw, pitchDeg: pitch, camera: camera, viewport: portrait))
            #expect(near(point.x, 195) && near(point.y, 350), "\(yaw), \(pitch): \(point)")
        }
    }

    @Test("With a 90° field of view, an anchor 45° right of the view centre is on the right edge")
    func rightEdge() throws {
        let camera = PanoramaCamera(yawDeg: 0, pitchDeg: 0, fieldOfViewDeg: 90)
        let right = try #require(PanoramaGeometry.project(yawDeg: 45, pitchDeg: 0, camera: camera, viewport: portrait))
        #expect(near(right.x, portrait.width) && near(right.y, 350))
        let left = try #require(PanoramaGeometry.project(yawDeg: -45, pitchDeg: 0, camera: camera, viewport: portrait))
        #expect(near(left.x, 0))
        // Anchor at yaw +90 with the camera turned to +45: right edge again.
        let turned = PanoramaCamera(yawDeg: 45, pitchDeg: 0, fieldOfViewDeg: 90)
        let ninety = try #require(PanoramaGeometry.project(yawDeg: 90, pitchDeg: 0, camera: turned, viewport: portrait))
        #expect(near(ninety.x, portrait.width))
        // In a square stage the same 90° spans both sides: pitch +45 is the top edge.
        let top = try #require(PanoramaGeometry.project(yawDeg: 0, pitchDeg: 45, camera: camera, viewport: square))
        #expect(near(top.y, 0) && near(top.x, 250))
    }

    @Test("Anchors behind the camera (or at 90° to it) are hidden")
    func behind() {
        let camera = PanoramaCamera(yawDeg: 0, pitchDeg: 0, fieldOfViewDeg: 90)
        #expect(PanoramaGeometry.project(yawDeg: 180, pitchDeg: 0, camera: camera, viewport: portrait) == nil)
        #expect(PanoramaGeometry.project(yawDeg: 120, pitchDeg: 10, camera: camera, viewport: portrait) == nil)
        #expect(PanoramaGeometry.project(yawDeg: 90, pitchDeg: 0, camera: camera, viewport: portrait) == nil)
        let facingBack = PanoramaCamera(yawDeg: 180, pitchDeg: 0)
        #expect(PanoramaGeometry.project(yawDeg: 0, pitchDeg: 0, camera: facingBack, viewport: portrait) == nil)
        #expect(PanoramaGeometry.project(yawDeg: -175, pitchDeg: 0, camera: facingBack, viewport: portrait) != nil, "across the ±180° seam")
    }

    @Test("In front but outside the field of view: projected, but not visible")
    func offScreen() throws {
        let camera = PanoramaCamera(yawDeg: 0, pitchDeg: 0, fieldOfViewDeg: 60)
        let point = try #require(PanoramaGeometry.project(yawDeg: 70, pitchDeg: 0, camera: camera, viewport: portrait))
        #expect(point.x > portrait.width)
        #expect(PanoramaGeometry.visiblePoint(yawDeg: 70, pitchDeg: 0, camera: camera, viewport: portrait) == nil)
        #expect(PanoramaGeometry.visiblePoint(yawDeg: 20, pitchDeg: 0, camera: camera, viewport: portrait) != nil)
        #expect(PanoramaGeometry.visiblePoint(of: .image(x: 0.5, y: 0.5), camera: camera, viewport: portrait) == nil, "image anchors are not placed on a panorama")
        #expect(PanoramaGeometry.visiblePoint(of: .spherical(yawDeg: 0, pitchDeg: 0), camera: camera, viewport: portrait) != nil)
    }

    @Test("Pitch sign: positive pitch is above the centre, negative below; yaw sign: positive is right")
    func signs() throws {
        let camera = PanoramaCamera(yawDeg: 0, pitchDeg: 0)
        let up = try #require(PanoramaGeometry.project(yawDeg: 0, pitchDeg: 20, camera: camera, viewport: portrait))
        let down = try #require(PanoramaGeometry.project(yawDeg: 0, pitchDeg: -20, camera: camera, viewport: portrait))
        let right = try #require(PanoramaGeometry.project(yawDeg: 20, pitchDeg: 0, camera: camera, viewport: portrait))
        #expect(up.y < 350 && down.y > 350)
        #expect(right.x > 195, "yaw grows to the right on screen: no mirror image")
        // Looking up moves a horizon anchor down the screen.
        let lookingUp = PanoramaCamera(yawDeg: 0, pitchDeg: 30)
        let horizon = try #require(PanoramaGeometry.project(yawDeg: 0, pitchDeg: 0, camera: lookingUp, viewport: portrait))
        #expect(horizon.y > 350)
    }

    @Test("Screen point → direction → screen point round-trips (authoring read-out)")
    func roundTrip() throws {
        let camera = PanoramaCamera(yawDeg: 170, pitchDeg: -25, fieldOfViewDeg: 80)
        for x in stride(from: 0.0, through: 390.0, by: 65) {
            for y in stride(from: 0.0, through: 700.0, by: 100) {
                let angles = PanoramaGeometry.angles(at: CGPoint(x: x, y: y), camera: camera, viewport: portrait)
                let back = try #require(PanoramaGeometry.project(yawDeg: angles.yawDeg, pitchDeg: angles.pitchDeg, camera: camera, viewport: portrait))
                #expect(near(back.x, x, 1e-6) && near(back.y, y, 1e-6))
            }
        }
    }

    @Test("Direction ↔ angles are inverse (06 §6 frame: −z forward)")
    func directionRoundTrip() {
        #expect(simd_distance(PanoramaGeometry.direction(yawDeg: 0, pitchDeg: 0), SIMD3(0, 0, -1)) < 1e-12)
        #expect(simd_distance(PanoramaGeometry.direction(yawDeg: 90, pitchDeg: 0), SIMD3(1, 0, 0)) < 1e-12)
        #expect(simd_distance(PanoramaGeometry.direction(yawDeg: 0, pitchDeg: 90), SIMD3(0, 1, 0)) < 1e-12)
        for yaw in stride(from: -170.0, through: 180.0, by: 35) {
            for pitch in stride(from: -80.0, through: 80.0, by: 20) {
                let angles = PanoramaGeometry.angles(of: PanoramaGeometry.direction(yawDeg: yaw, pitchDeg: pitch))
                #expect(abs(angles.yawDeg - yaw) < 1e-9 && abs(angles.pitchDeg - pitch) < 1e-9)
            }
        }
    }
}

// MARK: - Camera limits, gestures

@Suite("360° camera")
struct PanoramaCameraTests {
    @Test("Yaw wraps to (−180, 180]", arguments: [
        (0.0, 0.0), (190, -170), (-190, 170), (180, 180), (-180, 180), (360, 0), (540, 180), (-725, -5), (.nan, 0),
    ])
    func yawWrap(input: Double, expected: Double) {
        #expect(abs(PanoramaGeometry.wrapYaw(input) - expected) < 1e-9)
        #expect(abs(PanoramaCamera(yawDeg: input, pitchDeg: 0).yawDeg - expected) < 1e-9)
    }

    @Test("Pitch is clamped to ±85°, field of view to 40…100°")
    func clamps() {
        #expect(PanoramaCamera(yawDeg: 0, pitchDeg: 120).pitchDeg == 85)
        #expect(PanoramaCamera(yawDeg: 0, pitchDeg: -90).pitchDeg == -85)
        #expect(PanoramaCamera(yawDeg: 0, pitchDeg: 30).pitchDeg == 30)
        #expect(PanoramaCamera(yawDeg: 0, pitchDeg: 0, fieldOfViewDeg: 10).fieldOfViewDeg == 40)
        #expect(PanoramaCamera(yawDeg: 0, pitchDeg: 0, fieldOfViewDeg: 150).fieldOfViewDeg == 100)
        #expect(PanoramaGeometry.turned(PanoramaCamera(yawDeg: 0, pitchDeg: 80), pitchBy: 15).pitchDeg == 85)
        #expect(PanoramaGeometry.turned(PanoramaCamera(yawDeg: 170, pitchDeg: 0), yawBy: 30).yawDeg == -160)
    }

    @Test("Dragging right looks left, dragging down looks up; the drag wraps across ±180°")
    func pan() {
        let viewport = CGSize(width: 390, height: 700)
        let start = PanoramaCamera(yawDeg: 0, pitchDeg: 0, fieldOfViewDeg: 90)
        let right = PanoramaGeometry.panned(start, translation: CGSize(width: 100, height: 0), viewport: viewport)
        #expect(right.yawDeg < 0 && right.pitchDeg == 0)
        let down = PanoramaGeometry.panned(start, translation: CGSize(width: 0, height: 100), viewport: viewport)
        #expect(down.pitchDeg > 0 && down.yawDeg == 0)
        // One point at the centre subtends atan(1/f): 195 pt at FOV 90 → f = 195, so 195 pt ≈ 57.3°.
        let radian = PanoramaGeometry.panned(start, translation: CGSize(width: -195, height: 0), viewport: viewport)
        #expect(abs(radian.yawDeg - 180 / .pi) < 1e-9)
        let seam = PanoramaGeometry.panned(PanoramaCamera(yawDeg: 175, pitchDeg: 0, fieldOfViewDeg: 90), translation: CGSize(width: -40, height: 0), viewport: viewport)
        #expect(seam.yawDeg < -160)
        let clamped = PanoramaGeometry.panned(start, translation: CGSize(width: 0, height: 5000), viewport: viewport)
        #expect(clamped.pitchDeg == 85)
    }

    @Test("Pinching out narrows the field of view, within limits")
    func pinch() {
        let start = PanoramaCamera(yawDeg: 0, pitchDeg: 0, fieldOfViewDeg: 80)
        #expect(PanoramaGeometry.zoomed(start, magnification: 2).fieldOfViewDeg == 40)
        #expect(PanoramaGeometry.zoomed(start, magnification: 0.5).fieldOfViewDeg == 100)
        #expect(PanoramaGeometry.zoomed(start, magnification: 0).fieldOfViewDeg == 80)
    }

    @Test("Recenter: the node's start view; heading is relative to it")
    func initialAndRelative() {
        let node = FixtureTours.panoramaTestPattern.nodes[0]
        var shifted = node
        shifted.initialYawDeg = 120
        shifted.initialPitchDeg = -10
        let camera = PanoramaCamera.initial(for: shifted, fieldOfViewDeg: 60)
        #expect(camera == PanoramaCamera(yawDeg: 120, pitchDeg: -10, fieldOfViewDeg: 60))
        #expect(PanoramaGeometry.relativeYaw(PanoramaCamera(yawDeg: -150, pitchDeg: 0), initialYawDeg: 120) == 90)
    }

    @Test("Device motion: pitch from gravity, turning right (clockwise from above) increases yaw")
    func motion() {
        let camera = PanoramaCamera(yawDeg: 10, pitchDeg: 0)
        let upright = PanoramaMotion.step(camera, gravity: SIMD3(0, -1, 0), rotationRate: .zero, interval: 1 / 60)
        #expect(abs(upright.pitchDeg) < 1e-9 && upright.yawDeg == 10)
        let tiltedUp = PanoramaMotion.step(camera, gravity: SIMD3(0, -0.5, 0.5 * 3.0.squareRoot()), rotationRate: .zero, interval: 1 / 60)
        #expect(abs(tiltedUp.pitchDeg - 60) < 1e-9, "camera pointing 60° up")
        // Upright phone: world up is device +y. A negative rate about +y is clockwise seen from above (turning right).
        let turnedRight = PanoramaMotion.step(camera, gravity: SIMD3(0, -1, 0), rotationRate: SIMD3(0, -.pi / 2, 0), interval: 0.1)
        #expect(abs(turnedRight.yawDeg - 19) < 1e-9)
        #expect(PanoramaMotion.step(camera, gravity: .zero, rotationRate: .zero, interval: 0.1) == camera, "no gravity: ignored")
        #expect(PanoramaMotion.step(camera, gravity: SIMD3(0, -1, 0), rotationRate: SIMD3(0, 1, 0), interval: 2) == camera, "stale sample ignored")
    }
}

// MARK: - Renderer geometry

@Suite("360° renderer geometry")
struct PanoramaRendererGeometryTests {
    @Test("Camera orientation turns −z into the view direction")
    func orientation() {
        for yaw in stride(from: -180.0, through: 180.0, by: 45) {
            for pitch in [-60.0, -15, 0, 30, 85] {
                let camera = PanoramaCamera(yawDeg: yaw, pitchDeg: pitch)
                let forward = PanoramaGeometry.orientation(camera).act(SIMD3<Float>(0, 0, -1))
                let expected = PanoramaGeometry.direction(yawDeg: camera.yawDeg, pitchDeg: camera.pitchDeg)
                #expect(simd_distance(SIMD3<Double>(forward), expected) < 1e-5, "\(yaw), \(pitch)")
                let right = PanoramaGeometry.orientation(camera).act(SIMD3<Float>(1, 0, 0))
                #expect(simd_distance(SIMD3<Double>(right), PanoramaGeometry.basis(camera).right) < 1e-5)
            }
        }
    }

    @Test("Every sphere vertex carries the texture coordinate of its own direction (no mirror image)")
    func sphereTextureCoordinates() {
        let mesh = PanoramaGeometry.sphereMesh(yawSegments: 16, pitchSegments: 8, radius: 2)
        #expect(mesh.positions.count == 17 * 9)
        #expect(mesh.textureCoordinates.count == mesh.positions.count)
        #expect(mesh.indices.count == 16 * 8 * 6)
        #expect(mesh.indices.allSatisfy { Int($0) < mesh.positions.count })
        for (position, uv) in zip(mesh.positions, mesh.textureCoordinates) {
            #expect(abs(simd_length(position) - 2) < 1e-5)
            let angles = PanoramaGeometry.angles(of: SIMD3<Double>(position))
            let pitchFromT = (Double(uv.y) - 0.5) * 180
            #expect(abs(angles.pitchDeg - pitchFromT) < 1e-3)
            guard abs(angles.pitchDeg) < 89.9 else { continue } // yaw undefined at the poles
            let yawFromS = (Double(uv.x) - 0.5) * 360
            #expect(abs(PanoramaGeometry.wrapYaw(angles.yawDeg - yawFromS)) < 1e-3, "s=\(uv.x) yaw=\(angles.yawDeg)")
        }
        // Image columns left → right are directions left → right as seen from inside.
        #expect(PanoramaGeometry.textureCoordinate(yawDeg: 10, pitchDeg: 0).x > 0.5)
        #expect(PanoramaGeometry.textureCoordinate(yawDeg: 0, pitchDeg: 0) == SIMD2(0.5, 0.5))
        #expect(PanoramaGeometry.textureCoordinate(yawDeg: 0, pitchDeg: 90).y == 1, "top row of the image (t = 1 at the top)")
    }

    @Test("Textures wider than 4096 px are downsampled with the aspect ratio kept", arguments: [
        (8192, 4096, 4096, 2048), (4096, 2048, 4096, 2048), (6000, 3000, 4096, 2048), (5376, 2688, 4096, 2048),
        (16384, 8192, 4096, 2048), (2048, 1024, 2048, 1024), (6001, 3000, 4096, 2048), (0, 10, 0, 0),
    ])
    func textureSize(width: Int, height: Int, expectedWidth: Int, expectedHeight: Int) {
        let size = PanoramaGeometry.textureSize(width: width, height: height)
        #expect(size.width == expectedWidth && size.height == expectedHeight)
    }

    @Test("A smaller GPU or explicit limit wins")
    func textureLimit() {
        #expect(PanoramaGeometry.textureSize(width: 8192, height: 4096, deviceLimit: 2048) == (2048, 1024))
        #expect(PanoramaGeometry.textureSize(width: 8192, height: 4096, maxWidth: 8192) == (8192, 4096))
        #expect(PanoramaGeometry.maxTextureWidth == 4096)
    }

    @Test("Decoding downsamples large images (ImageIO)")
    func decode() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let data = UIGraphicsImageRenderer(size: CGSize(width: 1024, height: 512), format: format).pngData { context in
            UIColor.gray.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1024, height: 512))
        }
        let image = try #require(PanoramaTexture.decode(data, maxWidth: 256))
        #expect(image.cgImage?.width == 256 && image.cgImage?.height == 128)
        let full = try #require(PanoramaTexture.decode(data))
        #expect(full.cgImage?.width == 1024)
    }

    @Test("The test pattern is 2:1, sky on top, floor below, and labelled TEST PATTERN")
    func testPattern() throws {
        let image = PanoramaTestPattern.render(index: 0, northOffsetDeg: 0, size: CGSize(width: 512, height: 256))
        let cg = try #require(image.cgImage)
        #expect(cg.width == 512 && cg.height == 256)
        let top = try #require(pixel(cg, x: 100, y: 40)), bottom = try #require(pixel(cg, x: 100, y: 216))
        #expect(top.b > top.r, "bluish sky in the top half")
        #expect(bottom.r > bottom.b, "sandy floor in the bottom half")
        #expect(PanoramaTestPattern.burnedInText.hasPrefix("TEST PATTERN"))
        #expect(PanoramaTestPattern.size == CGSize(width: 4096, height: 2048))
        #expect(TourImageSource.samplePanorama(index: 0).pixelSize == (4096, 2048))
        #expect(TourImageSource.samplePanorama(index: 0).isSample)
    }

    private func pixel(_ image: CGImage, x: Int, y: Int) -> (r: Int, g: Int, b: Int)? {
        var bytes = [UInt8](repeating: 0, count: 4)
        guard let context = CGContext(
            data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        // Draw so that pixel (x, y) from the top-left lands on the 1 × 1 context.
        context.draw(image, in: CGRect(x: -x, y: -(image.height - 1 - y), width: image.width, height: image.height))
        return (Int(bytes[0]), Int(bytes[1]), Int(bytes[2]))
    }
}

// MARK: - Moving between panoramas

@Suite("360° heading between stops")
struct PanoramaHeadingTests {
    let tour = FixtureTours.panoramaTestPattern
    var a: TourNode { tour.nodes[0] }
    var b: TourNode { tour.nodes[1] }

    func link(_ anchor: TourAnchor, to target: TourNode) -> TourLink {
        TourLink(id: UUID(), toNodeID: target.id, label: .init(en: "x", tr: "x"), anchor: anchor)
    }

    @Test("Both north offsets known: the compass heading of the link is kept")
    func keepsHeading() {
        // A: north at yaw 0; B: north at yaw 90. Link at yaw 90 in A = east → east in B = yaw 180.
        #expect(PanoramaGeometry.arrivalYaw(currentYawDeg: 0, link: a.links[0], from: a, to: b) == 180)
        // Back: B link at yaw 0 = west → west in A = yaw −90.
        #expect(PanoramaGeometry.arrivalYaw(currentYawDeg: 33, link: b.links[0], from: b, to: a) == -90)
        // The link's direction wins over where the viewer happened to look.
        #expect(PanoramaGeometry.arrivalYaw(currentYawDeg: -120, link: link(.spherical(yawDeg: 45, pitchDeg: 0), to: b), from: a, to: b) == 135)
    }

    @Test("A link without a spherical anchor carries the current view's heading")
    func currentHeading() {
        #expect(PanoramaGeometry.arrivalYaw(currentYawDeg: 100, link: link(.image(x: 0.5, y: 0.5), to: b), from: a, to: b) == -170)
    }

    @Test("A north offset missing on either side, or a flat stop: the target's start view")
    func fallback() {
        var noNorth = b
        noNorth.northOffsetDeg = nil
        noNorth.initialYawDeg = -40
        #expect(PanoramaGeometry.arrivalYaw(currentYawDeg: 0, link: a.links[0], from: a, to: noNorth) == -40)
        var sourceNoNorth = a
        sourceNoNorth.northOffsetDeg = nil
        #expect(PanoramaGeometry.arrivalYaw(currentYawDeg: 0, link: a.links[0], from: sourceNoNorth, to: b) == b.initialYawDeg)
        var flat = a
        flat.projection = .flat
        #expect(PanoramaGeometry.arrivalYaw(currentYawDeg: 0, link: a.links[0], from: flat, to: b) == b.initialYawDeg)
    }

    @Test("Arrival keeps the zoom and uses the target's start pitch")
    func arrivalCamera() {
        var target = b
        target.initialPitchDeg = -12
        let camera = PanoramaGeometry.arrivalCamera(current: PanoramaCamera(yawDeg: 90, pitchDeg: 40, fieldOfViewDeg: 55), link: a.links[0], from: a, to: target)
        #expect(camera == PanoramaCamera(yawDeg: 180, pitchDeg: -12, fieldOfViewDeg: 55))
    }
}

// MARK: - Fixture, model and strings

@MainActor
@Suite("360° fixture and viewer model")
struct PanoramaModelTests {
    let tour = FixtureTours.panoramaTestPattern

    @Test("Labelled 360° fixture: drawn test patterns, spherical anchors, a way back from every link")
    func fixtureShape() throws {
        #expect(tour.isFixture && tour.kind == .panorama360)
        #expect(tour.placeID == FixtureData.fixturePlaceID)
        #expect(tour.nodes.allSatisfy { $0.projection == .equirectangular && $0.northOffsetDeg != nil })
        #expect(tour.nodes.allSatisfy { if case .samplePanorama = $0.image { true } else { false } })
        let anchors = tour.nodes.flatMap { $0.hotspots.map(\.anchor) + $0.links.map(\.anchor) }
        #expect(anchors.allSatisfy { if case .spherical = $0 { true } else { false } })
        #expect(tour.nodes[0].hotspots.count == 1 && tour.nodes[0].links.count == 1)
        for node in tour.nodes {
            #expect(node.summary.exitCount == node.links.count)
            #expect(node.summary.stopCount == tour.nodes.count)
            for link in node.links {
                let target = try #require(tour.node(id: link.toNodeID))
                #expect(target.links.contains { $0.toNodeID == node.id })
            }
        }
        // The photo walkthrough is unchanged (UI tests rely on its three stops).
        #expect(FixtureTours.walkthrough.nodes.count == 3)
        #expect(FixtureTours.walkthrough.nodes.allSatisfy { $0.projection == .flat })
    }

    @Test("Following the 360° link keeps the heading; showing a stop resets to its start view")
    func follow() async throws {
        let model = TourViewerModel(tour: tour)
        #expect(model.panoramaCamera == PanoramaCamera.initial(for: tour.nodes[0]))
        model.panoramaCamera = PanoramaCamera(yawDeg: 60, pitchDeg: 20, fieldOfViewDeg: 50)
        #expect(model.follow(tour.nodes[0].links[0]))
        #expect(model.currentNodeID == tour.nodes[1].id)
        #expect(model.panoramaCamera == PanoramaCamera(yawDeg: 180, pitchDeg: 0, fieldOfViewDeg: 50))
        #expect(model.show(nodeID: tour.nodes[0].id))
        #expect(model.panoramaCamera == PanoramaCamera(yawDeg: 0, pitchDeg: 0, fieldOfViewDeg: 50))
        model.panoramaCamera = PanoramaCamera(yawDeg: -100, pitchDeg: 10, fieldOfViewDeg: 50)
        model.recenterPanorama()
        #expect(model.panoramaCamera == PanoramaCamera(yawDeg: 0, pitchDeg: 0, fieldOfViewDeg: 50))
    }

    @Test("The test pattern loads as a 4096 × 2048 image")
    func testPatternImage() async throws {
        let model = TourViewerModel(tour: tour)
        await model.loadCurrentImage()
        guard case .loaded(let image) = model.imagePhase else {
            Issue.record("expected the test pattern, got \(model.imagePhase)")
            return
        }
        #expect(image.cgImage?.width == 4096 && image.cgImage?.height == 2048)
    }

    @Test("An initial node opens that stop after loading; an unknown one falls back to the start stop")
    func initialNode() async throws {
        let service = FakeToursService(tours: [tour])
        let model = TourViewerModel(tourID: tour.id, service: service, initialNodeID: tour.nodes[1].id)
        await model.load()
        #expect(model.currentNodeID == tour.nodes[1].id)
        #expect(model.panoramaCamera == PanoramaCamera.initial(for: tour.nodes[1]))

        let unknown = TourViewerModel(tourID: tour.id, service: service, initialNodeID: UUID())
        await unknown.load()
        #expect(unknown.currentNodeID == tour.startNodeID)

        let preloaded = TourViewerModel(tour: FixtureTours.walkthrough, initialNodeID: FixtureTours.walkthrough.nodes[2].id)
        #expect(preloaded.currentNodeID == FixtureTours.walkthrough.nodes[2].id)
    }
}

@Suite("360° strings")
struct PanoramaStringsTests {
    @Test("Heading relative to the start view")
    func heading() {
        #expect(TourStrings.panoramaHeading(relativeYawDeg: 0, pitchDeg: 0) == L("Facing the start view", "Başlangıç yönüne bakıyorsunuz"))
        #expect(TourStrings.panoramaHeading(relativeYawDeg: 90, pitchDeg: 0) == L("Facing 90° right of the start view", "Başlangıç yönünün 90° sağına bakıyorsunuz"))
        #expect(TourStrings.panoramaHeading(relativeYawDeg: -30.4, pitchDeg: 0) == L("Facing 30° left of the start view", "Başlangıç yönünün 30° soluna bakıyorsunuz"))
        #expect(TourStrings.panoramaHeading(relativeYawDeg: 180, pitchDeg: 0) == L("Facing away from the start view", "Başlangıç yönünün tersine bakıyorsunuz"))
        #expect(TourStrings.panoramaHeading(relativeYawDeg: 30, pitchDeg: 15) == L("Facing 30° right of the start view, 15° up", "Başlangıç yönünün 30° sağına bakıyorsunuz, 15° yukarı"))
        #expect(TourStrings.panoramaHeading(relativeYawDeg: 0, pitchDeg: -15) == L("Facing the start view, 15° down", "Başlangıç yönüne bakıyorsunuz, 15° aşağı"))
    }

    @Test("Honest labels: a still image with its capture date, never live")
    func labels() {
        #expect(TourStrings.panoramaImageLabel(capturedAt: nil, locale: Locale(identifier: "en_US")) == L("360° still image · capture date unknown", "360° sabit görüntü · çekim tarihi bilinmiyor"))
        let label = TourStrings.panoramaImageLabel(capturedAt: Date(timeIntervalSince1970: 1_795_773_600), locale: Locale(identifier: "en_US"))
        #expect(label.contains("2026") && label.hasPrefix(L("360° still image · captured", "360° sabit görüntü · çekim tarihi")))
        for text in [TourStrings.panoramaImageLabel(capturedAt: nil, locale: .current), TourStrings.testPatternDescription] {
            #expect(!text.lowercased().contains("live") && !text.lowercased().contains("canlı"))
        }
    }

    @Test("Turkish translations of the 360° controls ship in the module catalog")
    func turkish() throws {
        let path = try #require(Bundle.module.path(forResource: "tr", ofType: "lproj"))
        let tr = try #require(Bundle(path: path))
        let expected = [
            "Look left": "Sola bak", "Look right": "Sağa bak", "Look up": "Yukarı bak", "Look down": "Aşağı bak",
            "Recenter": "Başlangıç yönüne dön", "Test pattern": "Test deseni",
            "Look around by moving the phone": "Telefonu hareket ettirerek etrafa bak",
        ]
        for (key, value) in expected {
            #expect(tr.localizedString(forKey: key, value: nil, table: nil) == value, "\(key)")
        }
    }
}
