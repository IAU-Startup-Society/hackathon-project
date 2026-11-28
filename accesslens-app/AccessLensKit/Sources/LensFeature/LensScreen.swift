import APIClient
import AVFoundation
import DesignSystem
import Domain
import PhotosUI
import SpatialKit
import SwiftUI
import UIKit

/// The Lens tab (04 §5.5): full-screen camera with markers and labels (Tier A/B), or photo mode (Tier C, the
/// Simulator, or by choice). The save-to-place flow is supplied by the app target (features never import each other).
public struct LensScreen<CaptureFlow: View>: View {
    @Environment(\.lensService) private var lens
    @Environment(\.observationFactsService) private var facts
    @State private var model: LensModel?
    private let makeCamera: @MainActor () -> any LensCamera
    private let captureFlow: (CaptureDraft, @escaping () -> Void) -> CaptureFlow
    private let onExit: (() -> Void)?

    /// - Parameter onExit: when given, Lens shows a Close button (top-left) that calls it — for hosts that hide the
    ///   tab bar while the camera is full screen (docs/path-first/03 §2).
    public init(
        camera: @escaping @MainActor () -> any LensCamera = { ARLensCamera() },
        onExit: (() -> Void)? = nil,
        @ViewBuilder captureFlow: @escaping (_ draft: CaptureDraft, _ dismiss: @escaping () -> Void) -> CaptureFlow
    ) {
        makeCamera = camera
        self.onExit = onExit
        self.captureFlow = captureFlow
    }

    public var body: some View {
        if let model {
            LensContent(model: model, captureFlow: captureFlow, onExit: onExit)
        } else {
            Color.black.ignoresSafeArea().onAppear {
                model = LensModel(lens: lens, facts: facts, camera: makeCamera(), announce: { text in
                    AccessibilityNotification.Announcement(text).post()
                })
            }
        }
    }
}

struct LensContent<CaptureFlow: View>: View {
    @Bindable var model: LensModel
    let captureFlow: (CaptureDraft, @escaping () -> Void) -> CaptureFlow
    var onExit: (() -> Void)?
    @State private var trayPresented = false
    @State private var addPresented = false
    @State private var cameraDenied = false
    @State private var detailsPresented = false
    @Environment(\.scenePhase) private var scenePhase
    // Live 2.0: continuous scanning (docs/live-2). Created for AR mode once onboarding is done.
    @State private var live: LiveLensController?
    @Environment(\.activeProfile) private var activeProfile
    @Environment(\.lensService) private var lensService

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if model.mode == .ar, let ar = model.camera as? ARLensCamera {
                ARStage(model: model, controller: ar.controller, live: live, openTray: { trayPresented = true })
            } else {
                PhotoStage(model: model)
            }
            VStack(spacing: Spacing.s) {
                // Path first (docs/path-first/03 §2): one top bar, one bottom card, details on demand.
                if let live, model.mode == .ar, let ar = model.camera as? ARLensCamera {
                    PathTopBar(live: live, model: model, restartTracking: { ar.controller.reset() }, showDetails: { detailsPresented = true }, onExit: onExit)
                } else {
                    topBar
                }
                Spacer()
                if let live, model.mode == .ar, model.placingFindingID == nil {
                    PassageCard(live: live, showDetails: { detailsPresented = true })
                        // Attached to the card, not to the root: the root already presents the tray, add and
                        // onboarding sheets.
                        .sheet(isPresented: $detailsPresented) {
                            PassageDetailsSheet(live: live)
                                .presentationDetents([.medium, .large])
                                .presentationBackground(Color(uiColor: .systemGroupedBackground))
                        }
                }
                statusArea
                bottomBar
            }
            .padding(.horizontal, Spacing.m)
            .padding(.bottom, Spacing.s)
        }
        .task {
            if AVCaptureDevice.authorizationStatus(for: .video) == .denied || AVCaptureDevice.authorizationStatus(for: .video) == .restricted {
                cameraDenied = true
                model.setMode(.photo)
            }
            await model.appear()
            syncLive()
        }
        .onDisappear {
            live?.stop()
            model.disappear()
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                live?.stop()
                model.disappear()
            case .active: if !model.isInLens { Task { await model.appear(); syncLive() } }
            default: break
            }
        }
        .onChange(of: model.onboarding) { _, _ in syncLive() }
        .onChange(of: model.mode) { _, _ in syncLive() }
        .onChange(of: model.consent) { _, consent in live?.setBaseConsent(consent == .allowed) }
        .onChange(of: activeProfile.activeProfile?.body) { _, _ in
            live?.setProfile(activeProfile.activeProfile?.body, name: activeProfile.activeProfile?.name)
        }
        .sheet(isPresented: Binding(get: { model.onboarding != nil }, set: { _ in })) {
            switch model.onboarding {
            case .safety: SafetyCard { model.acknowledgeSafety() }
            case .consent(let provider): ConsentSheet(provider: provider) { model.decideConsent(allow: $0) }
            case nil: EmptyView()
            }
        }
        .sheet(isPresented: $trayPresented) {
            FindingsTray(model: model, captureFlow: captureFlow, onPlace: { trayPresented = false })
                .presentationDetents([.medium, .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
                // Solid, not glass: over the camera image the translucent sheet left section headers and the
                // toolbar Done below 4.5:1 (P05-T09 accessibility audit).
                .presentationBackground(Color(uiColor: .systemGroupedBackground))
        }
        .sheet(isPresented: $addPresented) { AddFeatureSheet(model: model) }

    }

    // MARK: Live 2.0

    /// Starts continuous scanning automatically in AR mode once onboarding is done; stops it otherwise.
    private func syncLive() {
        guard model.mode == .ar, model.onboarding == nil, model.isInLens, let ar = model.camera as? ARLensCamera else {
            live?.stop()
            return
        }
        let controller = live ?? LiveLensController(
            pipeline: LiveVisionPipeline(controller: ar.controller, engine: nil), lens: lensService,
            announce: { AccessibilityNotification.Announcement($0).post() }
        )
        live = controller
        controller.setProfile(activeProfile.activeProfile?.body, name: activeProfile.activeProfile?.name)
        controller.start(cloudConsentAllowed: model.consent == .allowed)
    }

    // MARK: Top

    private var topBar: some View {
        HStack(alignment: .top, spacing: Spacing.xs) {
            if let onExit { LensCloseButton(action: onExit) }
            if model.mode == .ar, let ar = model.camera as? ARLensCamera {
                Chip(text: TrackingText.text(ar.controller.trackingState), systemImage: ar.controller.trackingState.isNormal ? "checkmark.circle" : "move.3d")
                    .accessibilityIdentifier("lens.trackingChip")
            } else {
                // Two short status lines stacked, so neither clips next to Close and the options button.
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Chip(text: L("Photo mode"), systemImage: "photo")
                    Chip(text: L("Place: chosen when you save"), systemImage: "mappin")
                }
            }
            Spacer(minLength: 0)
            Menu {
                Button { Task { await model.reviewConsent() } } label: {
                    Label(model.consent == .allowed ? L("Cloud analysis: on") : L("Cloud analysis: off"), systemImage: "icloud")
                }
                Button { model.showSafetyCard() } label: { Label(L("Safety note"), systemImage: "exclamationmark.shield") }
                if model.mode == .ar, let ar = model.camera as? ARLensCamera {
                    Button { ar.controller.reset() } label: { Label(L("Restart tracking"), systemImage: "arrow.clockwise") }
                }
            } label: {
                Image(systemName: "ellipsis.circle.fill")
                    .font(.title2)
                    .frame(width: HitArea.minimum, height: HitArea.minimum)
                    .foregroundStyle(.white)
            }
            .accessibilityLabel(L("Lens options"))
        }
        .padding(.top, Spacing.xs)
    }

    // MARK: Status

    @ViewBuilder
    private var statusArea: some View {
        VStack(spacing: Spacing.xs) {
            if cameraDenied {
                Banner(text: L("Camera access is off. You can pick a photo instead, or allow the camera in Settings."), systemImage: "camera.badge.ellipsis")
            }
            if model.isMovingTooFast {
                Banner(text: L("Stop moving while scanning"), systemImage: "figure.stand", prominent: true)
                    .accessibilityIdentifier("lens.movingTooFast")
            }
            if let placing = model.placingFindingID, let item = model.item(placing) {
                PlacingBanner(model: model, item: item)
            }
            switch model.phase {
            case .analyzing:
                Chip(text: L("Analyzing… keep looking around"), systemImage: nil, showsProgress: true)
                    .accessibilityIdentifier("lens.analyzing")
            case .failed(let failure):
                FailureCard(failure: failure, retry: { model.retry() }, manual: { addPresented = true }, dismiss: { model.dismissFailure() })
            case .idle:
                if let result = model.lastResult {
                    Button { trayPresented = true } label: {
                        HStack(spacing: Spacing.xs) {
                            Text(result.count == 0 ? L("Last photo: no features suggested.") : L("\(result.count) suggestions — review in Findings"))
                                .font(.subheadline.weight(.semibold))
                            if result.isFixture { RecordedDemoBadge() }
                        }
                        .padding(.horizontal, Spacing.s)
                        .padding(.vertical, Spacing.xs)
                        // Solid surface + ink: on the thin material over the dark camera view the dark text fell
                        // below 4.5:1 (P05-T09 accessibility audit).
                        .foregroundStyle(Color.al.ink)
                        .background(Color.al.surface, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("lens.resultBanner")
                }
            }
            if model.providerUnavailable, !model.isManualMode {
                Banner(text: L("Can't reach AccessLens right now. You can still add features yourself."), systemImage: "wifi.exclamationmark")
            }
        }
    }

    // MARK: Bottom (thumb reach)

    private var bottomBar: some View {
        VStack(spacing: Spacing.s) {
            // In live AR mode the photo switch lives in the options menu (fewer controls over the camera).
            if model.camera.supportsAnchoring, !(model.mode == .ar && live != nil) {
                Picker(L("Mode"), selection: Binding(get: { model.mode }, set: { model.setMode($0) })) {
                    Text(L("AR")).tag(LensModel.Mode.ar)
                    Text(L("Photo")).tag(LensModel.Mode.photo)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 220)
                .accessibilityIdentifier("lens.modeSwitch")
            }
            HStack(alignment: .center) {
                Button { trayPresented = true } label: {
                    VStack(spacing: 2) {
                        Image(systemName: "list.bullet.rectangle").font(.title2)
                        // Saved/captured items for review — not the live observations on the camera.
                        Text(L("Review (\(model.findingCount))")).font(.caption.weight(.semibold))
                    }
                    .frame(minWidth: 76, minHeight: 56)
                    // Solid scrim, not material: white text stays ≥ 7:1 over any camera image (redesign 03 §1).
                    .background(Color.al.cameraScrim, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("lens.trayButton")
                Spacer()
                primaryButton
                Spacer()
                Button { addPresented = true } label: {
                    VStack(spacing: 2) {
                        Image(systemName: "plus.circle").font(.title2)
                        Text(L("Add")).font(.caption.weight(.semibold))
                    }
                    .frame(minWidth: 76, minHeight: 56)
                    // Solid scrim, not material: white text stays ≥ 7:1 over any camera image (redesign 03 §1).
                    .background(Color.al.cameraScrim, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Add feature"))
                .accessibilityIdentifier("lens.addFeature")
            }
            .foregroundStyle(.white)
        }
    }

    @ViewBuilder
    private var primaryButton: some View {
        if model.isManualMode {
            Button { Task { await model.reviewConsent() } } label: {
                VStack(spacing: 2) {
                    Image(systemName: "hand.raised").font(.title2)
                    Text(L("Manual mode")).font(.caption2.weight(.semibold))
                }
                .frame(width: 64, height: 64)
                .background(Color.al.cameraScrim, in: Circle())
                .overlay(Circle().strokeBorder(Color.white.opacity(0.5), lineWidth: 2))
            }
            .accessibilityLabel(L("Manual mode"))
            .accessibilityHint(L("Cloud analysis is off. Double-tap to change."))
            .accessibilityIdentifier("lens.manualMode")
        } else if model.mode == .ar {
            Button { model.analyze() } label: {
                ShutterLabel(systemImage: "camera.viewfinder", enabled: model.canAnalyze)
            }
            .disabled(!model.canAnalyze)
            // Live 2.0: scanning is continuous; this is the deliberate "capture this view for review / saving" action.
            .accessibilityLabel(L("Capture for review"))
            .accessibilityHint(L("Sends this one photo for suggestions you can review and save to a place."))
            .accessibilityIdentifier("lens.analyze")
        } else {
            PhotoSourceButton(model: model)
        }
    }
}

// MARK: - AR stage

struct ARStage: View {
    let model: LensModel
    let controller: ARSessionController
    var live: LiveLensController?
    let openTray: () -> Void

    var body: some View {
        ZStack {
            ARViewContainer(controller: controller)
                .ignoresSafeArea()
                .accessibilityLabel(L("Camera view"))
            if let live {
                // Object-shaped live overlay (2D, camera-aligned; not a 3D mesh).
                LiveOverlay(pipeline: live.pipeline)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
            MarkerLabels(model: model, controller: controller, open: { _ in openTray() })
                .ignoresSafeArea()
            if model.placingFindingID != nil {
                Color.clear
                    .contentShape(Rectangle())
                    .ignoresSafeArea()
                    .gesture(SpatialTapGesture(coordinateSpace: .local).onEnded { value in
                        Task { await model.placeByTap(at: value.location) }
                    })
                    .accessibilityHidden(true)
                Image(systemName: "plus.viewfinder")
                    .font(.system(size: 44, weight: .light))
                    .foregroundStyle(.white)
                    .shadow(radius: 2)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// SwiftUI labels next to markers (09 §3.5), positioned by SpatialKit's ~30 Hz projection; hidden off-screen.
struct MarkerLabels: View {
    let model: LensModel
    let controller: ARSessionController
    let open: (UUID) -> Void

    var body: some View {
        ZStack {
            ForEach(controller.markers.markers) { marker in
                if let point = controller.labels.positions[marker.id] ?? nil,
                   let first = marker.observationIds.lazy.compactMap({ model.item($0) }).first {
                    let far = (controller.labels.distances[marker.id] ?? 0) > LabelProjection.fadeDistance
                    Button { open(first.id) } label: {
                        HStack(spacing: Spacing.xxs) {
                            Image(systemName: LensText.featureSymbol(first.finding.featureType))
                            Text(LensText.label(first.finding))
                                .font(.caption.weight(.semibold))
                                .lineLimit(2)
                            if first.finding.isFixture {
                                Image(systemName: "play.rectangle").accessibilityHidden(true)
                            }
                        }
                        .padding(.horizontal, Spacing.xs)
                        .padding(.vertical, Spacing.xxs)
                        .background(.black.opacity(0.7), in: Capsule())
                        .foregroundStyle(.white)
                        .frame(minHeight: HitArea.minimum)
                    }
                    .buttonStyle(.plain)
                    .opacity(far ? 0.5 : 1)
                    .position(x: point.x, y: point.y - 30)
                    .accessibilityLabel(first.finding.isFixture ? LensText.label(first.finding) + ", " + L("Recorded demo result") : LensText.label(first.finding))
                    .accessibilityHint(L("Opens the findings list."))
                }
            }
        }
    }
}

struct PlacingBanner: View {
    let model: LensModel
    let item: LensModel.Item

    var body: some View {
        VStack(spacing: Spacing.xs) {
            Text(L("Tap the \(LensText.featureName(item.finding.featureType).lowercased()), or press Place at centre"))
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
            HStack {
                Button(L("Place at centre")) { Task { await model.placeAtCentre(item.id) } }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("lens.placeAtCentre")
                Button(L("Cancel")) { model.cancelPlacing() }
                    .buttonStyle(.bordered)
            }
        }
        .padding(Spacing.s)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: Radius.card))
    }
}

// MARK: - Photo stage (09 §5)

struct PhotoStage: View {
    let model: LensModel
    @Environment(\.activeProfile) private var activeProfile

    var body: some View {
        VStack {
            Spacer(minLength: 100)
            if let frameId = model.shownFrameId, let evidence = model.evidence[frameId] {
                let regions = model.visibleItems
                    .filter { $0.frameId == frameId }
                    .compactMap { item in item.finding.region.map { (item.id, $0, item.finding.reviewState.isConfirmed) } }
                EvidenceImage(evidence: evidence, regions: regions)
                    // Live 2.0: on-device object masks on the photo (image-only assessment, no distances).
                    .overlay {
                        PhotoSegmentationOverlay(
                            evidence: evidence,
                            needs: activeProfile.activeProfile.map { MobilityNeeds(profile: $0.body, name: $0.name) } ?? .unspecified
                        )
                        .allowsHitTesting(false)
                    }
                    .padding(.horizontal, Spacing.m)
            } else {
                VStack(spacing: Spacing.s) {
                    Image(systemName: "photo.on.rectangle.angled").font(.system(size: 48)).accessibilityHidden(true)
                    Text(L("Take or choose a photo of an entrance, ramp or stairs."))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(L("Photo mode shows suggestions on the photo. It doesn't place markers in the room."))
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .opacity(0.8)
                }
                .foregroundStyle(.white)
                .padding(Spacing.l)
            }
            Spacer(minLength: 220)
        }
    }
}

/// Camera, photo library (no full-library permission: `PhotosPicker`) and — on the Simulator or with the fixture
/// provider — the synthetic demo images.
struct PhotoSourceButton: View {
    let model: LensModel
    @State private var pickerItem: PhotosPickerItem?
    @State private var libraryPresented = false
    @State private var cameraPresented = false

    private var showsDemoImages: Bool {
        #if targetEnvironment(simulator)
        true
        #else
        model.provider?.isFixture == true
        #endif
    }

    var body: some View {
        Menu {
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button { cameraPresented = true } label: { Label(L("Take photo"), systemImage: "camera") }
            }
            Button { libraryPresented = true } label: { Label(L("Choose photo"), systemImage: "photo.on.rectangle") }
            if showsDemoImages {
                Section(L("Demo images (synthetic)")) {
                    ForEach(FixtureScene.allCases) { scene in
                        Button(scene.title) { analyze { try scene.frame() } }
                    }
                }
            }
            #if DEBUG
            // Live 2.0 evaluation (Debug builds only): `-ALLensDemoPhotos <folder>` lists local test photos here.
            if !debugPhotos.isEmpty {
                Section("Debug photos") {
                    ForEach(debugPhotos, id: \.self) { url in
                        Button("Debug photo: \(url.lastPathComponent)") {
                            analyze { try PhotoFrameEncoder.frame(PhotoFrameEncoder.encode(imageData: Data(contentsOf: url))) }
                        }
                    }
                }
            }
            #endif
        } label: {
            ShutterLabel(systemImage: "camera.aperture", enabled: model.canAnalyze)
        }
        .disabled(!model.canAnalyze)
        .accessibilityLabel(L("Analyze a photo"))
        .accessibilityHint(L("Take or choose one photo to send for suggestions."))
        .accessibilityIdentifier("lens.analyzePhoto")
        .photosPicker(isPresented: $libraryPresented, selection: $pickerItem, matching: .images, preferredItemEncoding: .compatible)
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            pickerItem = nil
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self) else { return }
                analyze { try PhotoFrameEncoder.frame(PhotoFrameEncoder.encode(imageData: data)) }
            }
        }
        .sheet(isPresented: $cameraPresented) {
            CameraCapture { image in
                cameraPresented = false
                guard let image else { return }
                analyze {
                    guard let data = image.jpegData(compressionQuality: 0.95) else { throw PhotoFrameEncoder.EncodeError.encode }
                    return try PhotoFrameEncoder.frame(PhotoFrameEncoder.encode(imageData: data))
                }
            }
            .ignoresSafeArea()
        }
    }

    #if DEBUG
    private var debugPhotos: [URL] {
        guard let dir = UserDefaults.standard.string(forKey: "ALLensDemoPhotos"),
              let files = try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: dir), includingPropertiesForKeys: nil)
        else { return [] }
        return files.filter { $0.pathExtension.lowercased() == "jpg" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
    #endif

    private func analyze(_ make: () throws -> CapturedFrame) {
        guard let frame = try? make() else { return }
        model.analyzePhoto(frame)
    }
}

/// System camera for photo mode (Tier C). The image is re-encoded upright without metadata before upload.
struct CameraCapture: UIViewControllerRepresentable {
    let completion: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(completion: completion) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let completion: (UIImage?) -> Void
        init(completion: @escaping (UIImage?) -> Void) { self.completion = completion }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            completion(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { completion(nil) }
    }
}

// MARK: - Small pieces

enum TrackingText {
    static func text(_ state: TrackingStateCode) -> String {
        switch state {
        case .normal: L("Ready")
        case .limitedExcessiveMotion: L("Slow down")
        case .limitedInsufficientFeatures: L("Aim at a textured surface")
        case .limitedRelocalizing: L("Hold on, finding where you are")
        case .limitedInitializing, .notAvailable: L("Move slowly to start")
        }
    }
}

/// Camera shutter (redesign 05 §6): white ring around a lime disc — the one brand moment on the camera screen.
/// Lime here means "AccessLens action", not a verdict about what the camera sees.
struct ShutterLabel: View {
    let systemImage: String
    let enabled: Bool

    var body: some View {
        Image(systemName: systemImage)
            .font(.title2.weight(.semibold))
            .foregroundStyle(enabled ? Color.al.onAccent : Color.white.opacity(0.7))
            .frame(width: 60, height: 60)
            .background(enabled ? Color.al.accent : Color.al.cameraScrim, in: Circle())
            .padding(5)
            .overlay(Circle().strokeBorder(Color.white.opacity(enabled ? 0.95 : 0.5), lineWidth: 3))
    }
}

struct Chip: View {
    let text: String
    let systemImage: String?
    var showsProgress = false

    var body: some View {
        HStack(spacing: Spacing.xxs) {
            if showsProgress { ProgressView().tint(.white) }
            if let systemImage { Image(systemName: systemImage).accessibilityHidden(true) }
            Text(text).font(.caption.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Spacing.s)
        .padding(.vertical, Spacing.xs)
        .background(Color.al.cameraScrim, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
        .foregroundStyle(.white)
        .accessibilityElement(children: .combine)
    }
}

struct Banner: View {
    let text: String
    let systemImage: String
    var prominent = false

    var body: some View {
        Label(text, systemImage: systemImage)
            .font(prominent ? .headline : .subheadline)
            .padding(Spacing.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Solid surface, not thin material: ink on material over the camera view is below 4.5:1 (P05-T09).
            // Caution uses the uncertain status colour (white on it 5.0:1), not a raw orange.
            .background(prominent ? AnyShapeStyle(Color(ColorToken.statusGaps.light)) : AnyShapeStyle(Color.al.surface), in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
            .foregroundStyle(prominent ? Color.white : Color.al.ink)
            .accessibilityElement(children: .combine)
    }
}

struct FailureCard: View {
    let failure: LensFailure
    let retry: () -> Void
    let manual: () -> Void
    let dismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Label(failure.message, systemImage: "exclamationmark.triangle")
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                if failure.canRetry {
                    Button(L("Try again"), action: retry).buttonStyle(.borderedProminent)
                }
                Button(L("Add manually"), action: manual).buttonStyle(.bordered)
                Spacer()
                Button(action: dismiss) { Image(systemName: "xmark") }
                    .accessibilityLabel(L("Dismiss"))
                    .frame(width: HitArea.minimum, height: HitArea.minimum)
            }
        }
        .padding(Spacing.s)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: Radius.card))
        .accessibilityIdentifier("lens.failure")
    }
}
