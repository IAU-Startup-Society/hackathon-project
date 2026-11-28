// 360° viewer for equirectangular tour nodes (09 §6.2, P1 "360° tour").
//
// Renderer: RealityKit `RealityView` with a `.virtual` (non-AR) camera — all APIs used here are iOS 18.0+ in the
// iOS 26.4 SDK (checked in the swiftinterface: `RealityViewCamera.virtual`, `PerspectiveCameraComponent
// .fieldOfViewOrientation`, `UnlitMaterial(applyPostProcessToneMap:)`, `UnlitMaterial.faceCulling`,
// `TextureResource(image:options:) async`). The panorama is an unlit, inside-out sphere built with `MeshDescriptor`
// (`PanoramaGeometry.sphereMesh`) and a `PerspectiveCamera` at its centre. Why:
// - SceneKit (`SCNView`): soft-deprecated at WWDC25 (session 288, "not recommended" for new apps); 03 §6 also says
//   "no SceneKit". Not used.
// - RealityKit (chosen, 03 §6's plan): Apple's maintained 3D renderer, runs in the Simulator and on every iOS 18
//   device. Instead of `MeshResource.generateSphere` (unknown UV convention, fixed tessellation, and a mirror image when
//   seen from inside) the sphere is generated here: every vertex sits at `PanoramaGeometry.direction(yaw, pitch)` and
//   carries the texture coordinate of that same yaw/pitch, so screen-right is yaw-increasing by construction (no
//   mirror), the hotspot overlay (`PanoramaGeometry.project`) and the image use one set of formulas, the seam at
//   ±180° has duplicated vertices (no mipmap seam line), and 128 × 64 segments keep facets far below a pixel.
// - Metal (a full-screen ray-lookup shader) would also work and is the fallback if RealityKit misbehaves on a device;
//   it is not needed today.
//
// Texture size: images wider than `PanoramaGeometry.maxTextureWidth` (4096 px) are downsampled while decoding
// (`PanoramaTexture.decode`, ImageIO thumbnailing — the full-size bitmap is never decoded). 4096 × 2048 RGBA is
// 32 MiB (+ ⅓ for mipmaps). The A15 (iPhone 13, GPU family Apple8) supports 16 384 px textures, so memory, not the
// GPU, is the limit: 8192 × 4096 would be 128 MiB (≈ 171 MiB with mipmaps) per copy. Raise the constant only after
// measuring memory on an iPhone 13.

import CoreMotion
import DesignSystem
import Domain
import ImageIO
import RealityKit
import OSLog
import SwiftUI
import UIKit

// MARK: - Texture decoding

enum PanoramaTexture {
    /// Decodes image data, downsampled so neither side exceeds `maxWidth` (aspect kept, EXIF orientation applied).
    static func decode(_ data: Data, maxWidth: Int = PanoramaGeometry.maxTextureWidth) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { return UIImage(data: data) }
        let target = PanoramaGeometry.textureSize(width: width, height: height, maxWidth: maxWidth)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: max(target.width, target.height),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return UIImage(data: data) }
        return UIImage(cgImage: image)
    }

    /// Redraws a CGImage at `size` (only used when an already-decoded image is larger than the texture limit).
    static func resized(_ image: CGImage, to size: (width: Int, height: Int)) -> CGImage? {
        guard let context = CGContext(
            data: nil, width: size.width, height: size.height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: size.width, height: size.height))
        return context.makeImage()
    }
}

// MARK: - RealityKit renderer

/// Holds the scene: an inside-out sphere carrying the panorama and a perspective camera at its centre.
@MainActor
final class PanoramaScene {
    private static let logger = Logger(subsystem: "org.iaustartupsociety.accesslens", category: "panorama")
    static let radius: Float = 10

    let root = Entity()
    private let sphere = ModelEntity()
    private let cameraEntity = PerspectiveCamera()
    private var imageID: ObjectIdentifier?

    init() {
        let mesh = PanoramaGeometry.sphereMesh(radius: Self.radius)
        var descriptor = MeshDescriptor(name: "panorama")
        descriptor.positions = MeshBuffers.Positions(mesh.positions)
        descriptor.textureCoordinates = MeshBuffers.TextureCoordinates(mesh.textureCoordinates)
        descriptor.primitives = .triangles(mesh.indices)
        do {
            sphere.model = ModelComponent(mesh: try MeshResource.generate(from: [descriptor]), materials: [UnlitMaterial(color: .black)])
        } catch {
            Self.logger.error("panorama: sphere mesh failed: \(error.localizedDescription, privacy: .public)")
        }
        cameraEntity.camera.near = 0.05
        cameraEntity.camera.far = Self.radius * 4
        root.addChild(sphere)
        root.addChild(cameraEntity)
    }

    /// Points the camera: yaw right = rotation about +y by −yaw, then pitch up about the camera's x axis. RealityKit
    /// cameras look along −z, the same frame as `PanoramaGeometry`, so `orientation · (0, 0, −1)` equals
    /// `PanoramaGeometry.direction(yaw, pitch)`. The field of view spans the shorter side of the viewport.
    func apply(_ camera: PanoramaCamera, viewport: CGSize) {
        cameraEntity.orientation = PanoramaGeometry.orientation(camera)
        cameraEntity.camera.fieldOfViewOrientation = viewport.width <= viewport.height ? .horizontal : .vertical
        cameraEntity.camera.fieldOfViewInDegrees = Float(camera.fieldOfViewDeg)
    }

    /// Uploads the image once per UIImage instance (mipmapped; downsampled to `maxTextureWidth` if needed).
    /// Unlit and without tone mapping, so the picture keeps its own colours. Returns true once the image is showing.
    @discardableResult
    func setImage(_ image: UIImage) async -> Bool {
        let id = ObjectIdentifier(image)
        guard imageID != id else { return true }
        guard var cgImage = image.cgImage else { return false }
        imageID = id
        let size = PanoramaGeometry.textureSize(width: cgImage.width, height: cgImage.height)
        if size.width != cgImage.width, let resized = PanoramaTexture.resized(cgImage, to: size) {
            cgImage = resized
        }
        do {
            let texture = try await TextureResource(image: cgImage, options: .init(semantic: .color, mipmapsMode: .allocateAndGenerateAll))
            guard imageID == id else { return false }
            var material = UnlitMaterial(applyPostProcessToneMap: false)
            material.color = .init(tint: .white, texture: .init(texture))
            // Seen from inside: draw both faces (the mesh's winding then does not matter).
            material.faceCulling = .none
            sphere.model?.materials = [material]
            return true
        } catch {
            Self.logger.error("panorama: texture upload failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}

/// Creates the scene on first use. `@State` evaluates its initial value every time the view struct is re-created
/// (every drag frame), so the box is cheap and the scene (mesh + entities) is built once per stage.
@MainActor
final class PanoramaSceneBox {
    private var built: PanoramaScene?

    var scene: PanoramaScene {
        if let built { return built }
        let scene = PanoramaScene()
        built = scene
        return scene
    }
}

/// The RealityKit surface (non-AR: `.virtual` camera, iOS 18+). Re-applies the camera whenever SwiftUI updates it.
struct PanoramaRealityView: View {
    let image: UIImage
    let camera: PanoramaCamera
    let viewport: CGSize
    @State private var box = PanoramaSceneBox()
    /// False until the texture is on the sphere (a 4096 px upload can take a moment): a progress view covers the black.
    @State private var isShowingImage = false

    var body: some View {
        RealityView { content in
            content.camera = .virtual
            content.add(box.scene.root)
            box.scene.apply(camera, viewport: viewport)
        } update: { _ in
            box.scene.apply(camera, viewport: viewport)
        }
        .realityViewCameraControls(.none)
        .background(Color.black)
        .overlay {
            if !isShowingImage {
                ProgressView { Text(TourStrings.loadingImage) }
                    .padding(Spacing.m)
                    .background(Color.al.surface, in: RoundedRectangle(cornerRadius: Radius.card))
            }
        }
        .task(id: ObjectIdentifier(image)) {
            isShowingImage = false
            isShowingImage = await box.scene.setImage(image)
        }
    }
}

// MARK: - Device motion

/// Optional look-around by moving the phone. Off by default; never on with Reduce Motion. Not available in the
/// Simulator (no device-motion hardware), so the toggle is hidden there.
@MainActor
final class PanoramaMotionController {
    private let manager = CMMotionManager()
    private var lastTimestamp: TimeInterval?

    var isAvailable: Bool { manager.isDeviceMotionAvailable }

    func start(onSample: @escaping @MainActor (_ gravity: SIMD3<Double>, _ rotationRate: SIMD3<Double>, _ interval: Double) -> Void) {
        guard isAvailable, !manager.isDeviceMotionActive else { return }
        lastTimestamp = nil
        manager.deviceMotionUpdateInterval = 1.0 / 60
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let motion else { return }
            let gravity = SIMD3(motion.gravity.x, motion.gravity.y, motion.gravity.z)
            let rate = SIMD3(motion.rotationRate.x, motion.rotationRate.y, motion.rotationRate.z)
            let timestamp = motion.timestamp
            MainActor.assumeIsolated {
                guard let self else { return }
                defer { self.lastTimestamp = timestamp }
                guard let last = self.lastTimestamp else { return }
                onSample(gravity, rate, timestamp - last)
            }
        }
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
        lastTimestamp = nil
    }
}

// MARK: - Stage

/// The 360° stage: the RealityKit panorama, drag / pinch / double-tap gestures, hotspot and link markers projected from
/// their spherical anchors, and a row of labelled look controls so VoiceOver, Switch Control and Voice Control users
/// can turn without gestures. The image element is adjustable (swipe up/down = look right/left) and carries every
/// look action plus one "Open point" action per hotspot, so points that are off screen stay reachable.
struct PanoramaStage: View {
    let node: TourNode
    let image: UIImage
    @Binding var camera: PanoramaCamera
    var debugCoordinates = false
    let onHotspot: (Hotspot) -> Void
    let onLink: (TourLink) -> Void

    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var dragStart: PanoramaCamera?
    @State private var pinchStart: PanoramaCamera?
    @State private var motion = PanoramaMotionController()
    @State private var motionOn = false
    @State private var debugTap: (yawDeg: Double, pitchDeg: Double)?

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { proxy in
                let viewport = proxy.size
                ZStack(alignment: .topLeading) {
                    PanoramaRealityView(image: image, camera: camera, viewport: viewport)
                        .accessibilityHidden(true)
                    gestureLayer(viewport: viewport)
                    markers(viewport: viewport)
                    if debugCoordinates, let debugTap {
                        debugReadout(debugTap)
                    }
                }
                .frame(width: viewport.width, height: viewport.height)
                .clipped()
            }
            .accessibilityElement(children: .contain)
            controls
        }
        .onChange(of: reduceMotion) { _, reduce in
            if reduce { setMotion(false) }
        }
        .onDisappear { motion.stop() }
    }

    // MARK: Gestures and the image element

    private func gestureLayer(viewport: CGSize) -> some View {
        let surface = Color.clear
            .contentShape(Rectangle())
            .gesture(dragGesture(viewport: viewport))
            .simultaneousGesture(pinchGesture)
            .onTapGesture(count: 2) { recenter(announce: false) }
            .simultaneousGesture(debugTapGesture(viewport: viewport), including: debugCoordinates ? .all : .subviews)
        return accessible(surface)
    }

    private func dragGesture(viewport: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                let start = dragStart ?? camera
                dragStart = start
                camera = PanoramaGeometry.panned(start, translation: value.translation, viewport: viewport)
            }
            .onEnded { _ in dragStart = nil }
    }

    private var pinchGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let start = pinchStart ?? camera
                pinchStart = start
                camera.fieldOfViewDeg = PanoramaGeometry.zoomed(start, magnification: value.magnification).fieldOfViewDeg
            }
            .onEnded { _ in pinchStart = nil }
    }

    /// Authoring aid (Debug): a tap reports the spherical anchor under the finger.
    private func debugTapGesture(viewport: CGSize) -> some Gesture {
        SpatialTapGesture().onEnded { value in
            guard debugCoordinates else { return }
            let angles = PanoramaGeometry.angles(at: value.location, camera: camera, viewport: viewport)
            debugTap = angles
            let id = node.id.uuidString.lowercased()
            let yaw = String(format: "%.1f", angles.yawDeg), pitch = String(format: "%.1f", angles.pitchDeg)
            TourDebug.logger.debug("tour anchor node=\(id, privacy: .public) yaw \(yaw, privacy: .public) pitch \(pitch, privacy: .public)")
            print("TOUR-ANCHOR node=\(id) {\"kind\":\"spherical\",\"yawDeg\":\(yaw),\"pitchDeg\":\(pitch)}")
        }
    }

    /// The image element: label, heading as value, adjustable (look right/left) and named actions.
    private func accessible(_ surface: some View) -> some View {
        let step = PanoramaGeometry.yawStepDeg, pitchStep = PanoramaGeometry.pitchStepDeg, zoomStep = PanoramaGeometry.zoomStepDeg
        let labelled = surface
            .accessibilityElement()
            .accessibilityLabel(Text(imageDescription))
            .accessibilityValue(Text(heading))
            .accessibilityHint(Text(TourStrings.panoramaHint))
            .accessibilityAddTraits(.isImage)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: look(yaw: step, announce: false)
                case .decrement: look(yaw: -step, announce: false)
                @unknown default: break
                }
            }
        let actions = labelled
            .accessibilityAction(named: Text(TourStrings.lookLeft)) { look(yaw: -step) }
            .accessibilityAction(named: Text(TourStrings.lookRight)) { look(yaw: step) }
            .accessibilityAction(named: Text(TourStrings.lookUp)) { look(pitch: pitchStep) }
            .accessibilityAction(named: Text(TourStrings.lookDown)) { look(pitch: -pitchStep) }
            .accessibilityAction(named: Text(TourStrings.zoomIn)) { zoom(by: -zoomStep) }
            .accessibilityAction(named: Text(TourStrings.zoomOut)) { zoom(by: zoomStep) }
            .accessibilityAction(named: Text(TourStrings.recenter)) { recenter(announce: true) }
        return actions
            .accessibilityActions {
                ForEach(node.hotspots) { hotspot in
                    Button(TourStrings.openPoint(TourStrings.hotspotTitle(hotspot, locale: locale))) { onHotspot(hotspot) }
                }
            }
            .accessibilitySortPriority(1000)
            .accessibilityIdentifier("panoramaStage")
    }

    private var imageDescription: String {
        node.image.isSample ? TourStrings.testPatternDescription : TourStrings.panoramaImageDescription(node.caption.resolved(for: locale))
    }

    private var heading: String {
        TourStrings.panoramaHeading(
            relativeYawDeg: PanoramaGeometry.relativeYaw(camera, initialYawDeg: node.initialYawDeg),
            pitchDeg: camera.pitchDeg
        )
    }

    // MARK: Markers

    private func markers(viewport: CGSize) -> some View {
        AnchoredLayout(fitted: CGRect(origin: .zero, size: viewport)) {
            // Link markers duplicate the bottom-bar buttons, so they are hidden from VoiceOver (as on flat photos).
            ForEach(node.links) { link in
                if let point = PanoramaGeometry.visiblePoint(of: link.anchor, camera: camera, viewport: viewport) {
                    LinkMarker(label: link.label.resolved(for: locale)) { onLink(link) }
                        .layoutValue(key: AnchorPointKey.self, value: normalized(point, in: viewport))
                        .accessibilityHidden(true)
                }
            }
            ForEach(Array(node.hotspots.enumerated()), id: \.element.id) { index, hotspot in
                if let point = PanoramaGeometry.visiblePoint(of: hotspot.anchor, camera: camera, viewport: viewport) {
                    HotspotMarker(hotspot: hotspot, locale: locale) { onHotspot(hotspot) }
                        .layoutValue(key: AnchorPointKey.self, value: normalized(point, in: viewport))
                        .accessibilitySortPriority(Double(node.hotspots.count - index))
                }
            }
        }
    }

    private func normalized(_ point: CGPoint, in viewport: CGSize) -> CGPoint {
        CGPoint(x: point.x / max(viewport.width, 1), y: point.y / max(viewport.height, 1))
    }

    private func debugReadout(_ angles: (yawDeg: Double, pitchDeg: Double)) -> some View {
        Text(String(format: "yaw %.1f° · pitch %.1f°", angles.yawDeg, angles.pitchDeg))
            .font(.footnote.monospacedDigit())
            .foregroundStyle(Color.al.ink)
            .padding(Spacing.xs)
            .background(Color.al.surface, in: RoundedRectangle(cornerRadius: Radius.card))
            .padding(Spacing.xs)
            .allowsHitTesting(false)
            .accessibilityIdentifier("tourDebugReadout")
    }

    // MARK: Controls

    private var controls: some View {
        FlowLayout(spacing: Spacing.xs) {
            controlButton(TourStrings.lookLeft, "arrow.left", "panoramaLookLeft") { look(yaw: -PanoramaGeometry.yawStepDeg) }
            controlButton(TourStrings.lookRight, "arrow.right", "panoramaLookRight") { look(yaw: PanoramaGeometry.yawStepDeg) }
            controlButton(TourStrings.lookUp, "arrow.up", "panoramaLookUp") { look(pitch: PanoramaGeometry.pitchStepDeg) }
            controlButton(TourStrings.lookDown, "arrow.down", "panoramaLookDown") { look(pitch: -PanoramaGeometry.pitchStepDeg) }
            controlButton(TourStrings.recenter, "scope", "panoramaRecenter") { recenter(announce: true) }
            if motion.isAvailable {
                Toggle(isOn: Binding(get: { motionOn }, set: { setMotion($0) })) {
                    Label(TourStrings.motionLook, systemImage: "iphone.gen3.radiowaves.left.and.right")
                        .labelStyle(.iconOnly)
                        .frame(minWidth: HitArea.minimum, minHeight: HitArea.minimum)
                }
                .toggleStyle(.button)
                .buttonStyle(NeutralButtonStyle())
                .disabled(reduceMotion)
                .accessibilityHint(reduceMotion ? Text(TourStrings.motionLookReduceMotion) : Text(""))
                .accessibilityIdentifier("panoramaMotionToggle")
            }
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.al.surface)
    }

    private func controlButton(_ title: String, _ symbol: String, _ id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .labelStyle(.iconOnly)
                .frame(minWidth: HitArea.minimum, minHeight: HitArea.minimum)
        }
        .buttonStyle(NeutralButtonStyle())
        .accessibilityLabel(Text(title))
        .accessibilityInputLabels([Text(title)])
        .accessibilityIdentifier(id)
    }

    // MARK: Actions

    private func look(yaw: Double = 0, pitch: Double = 0, announce: Bool = true) {
        camera = PanoramaGeometry.turned(camera, yawBy: yaw, pitchBy: pitch)
        if announce { post(heading) }
    }

    private func zoom(by delta: Double) {
        camera = PanoramaGeometry.turned(camera, fieldOfViewBy: delta)
    }

    private func recenter(announce: Bool) {
        camera = PanoramaCamera.initial(for: node, fieldOfViewDeg: camera.fieldOfViewDeg)
        if announce { post(heading) }
    }

    private func post(_ text: String) {
        AccessibilityNotification.Announcement(text).post()
    }

    private func setMotion(_ on: Bool) {
        let enable = on && !reduceMotion && motion.isAvailable
        motionOn = enable
        if enable {
            motion.start { gravity, rate, interval in
                camera = PanoramaMotion.step(camera, gravity: gravity, rotationRate: rate, interval: interval)
            }
        } else {
            motion.stop()
        }
    }
}
