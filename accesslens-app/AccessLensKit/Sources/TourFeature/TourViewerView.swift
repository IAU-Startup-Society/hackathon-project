import APIClient
import DesignSystem
import Domain
import OSLog
import SwiftUI

/// AccessView tour viewer (04 §5.8, 09 §6.2), presented full screen.
/// Flat photos are aspect-fitted; hotspots and link markers sit at normalised image coordinates converted through
/// the fitted rectangle. Equirectangular stops open in the 360° viewer (`PanoramaStage`), with markers projected from
/// their yaw/pitch anchors. Movement always has labelled buttons in the bottom bar. A text tour shows the whole tour
/// as an accessible list. Links are never coloured or described as usable (09 §6.4).
public struct TourViewerView: View {
    @Environment(\.toursService) private var toursService
    private let tourID: UUID
    private let preloaded: TourDetail?
    private let initialNodeID: UUID?

    /// - Parameter initialNodeID: stop to open first (e.g. a journey preview opening the tour at a checkpoint's stop);
    ///   nil or unknown = the tour's start stop.
    public init(tourID: UUID, initialNodeID: UUID? = nil) {
        self.tourID = tourID
        self.preloaded = nil
        self.initialNodeID = initialNodeID
    }

    /// Shows a tour that is already loaded (previews, the Debug 360° fixture).
    public init(tour: TourDetail, initialNodeID: UUID? = nil) {
        self.tourID = tour.id
        self.preloaded = tour
        self.initialNodeID = initialNodeID
    }

    public var body: some View {
        TourViewerContent(
            model: preloaded.map { TourViewerModel(tour: $0, initialNodeID: initialNodeID) }
                ?? TourViewerModel(tourID: tourID, service: toursService, initialNodeID: initialNodeID)
        )
        .id(ObjectIdentifier(toursService as AnyObject))
    }
}

/// Debug-only authoring aid (09 §6.3 step 5): tapping the image reports the normalised (x, y) of the tap so anchors
/// can be written into the tour manifest. Toggle with a long press on the stop title, or launch with
/// `-ALTourDebugCoordinates YES`. Compiled out of Demo and Release builds.
enum TourDebug {
    static var enabledAtLaunch: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "ALTourDebugCoordinates")
        #else
        false
        #endif
    }

    static var isAvailable: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }

    static let logger = Logger(subsystem: "org.iaustartupsociety.accesslens", category: "tour-authoring")

    static func readout(_ point: CGPoint) -> String {
        String(format: "x %.3f · y %.3f", point.x, point.y)
    }
}

struct TourViewerContent: View {
    @State var model: TourViewerModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AccessibilityFocusState private var titleFocused: Bool
    @State private var debugCoordinates = TourDebug.enabledAtLaunch
    @State private var debugTap: CGPoint?

    var body: some View {
        content
            .background(Color.al.canvas.ignoresSafeArea())
            .task { await model.load() }
            .task(id: model.currentNodeID) { await model.loadCurrentImage() }
            .sheet(item: $model.selectedHotspot) { hotspot in
                HotspotCardView(hotspot: hotspot, tourIsFixture: model.tour?.isFixture ?? false)
            }
            .onChange(of: model.currentNodeID) { old, new in
                guard old != nil, new != nil, let node = model.currentNode else { return }
                debugTap = nil
                AccessibilityNotification.Announcement(TourStrings.stopAnnouncement(node, locale: locale)).post()
                titleFocused = true
            }
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .loading:
            VStack(spacing: 0) {
                closeOnlyBar
                ProgressView { Text(TourStrings.loadingTour) }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        case .failed(let error):
            VStack(spacing: 0) {
                closeOnlyBar
                ErrorStateView(title: TourStrings.tourFailed, message: TourStrings.errorMessage(error)) {
                    Task { await model.load() }
                }
            }
        case .loaded(let tour):
            if let node = model.currentNode {
                if model.showsTextTour {
                    // One scroll view for the whole screen: at large text sizes no fixed bar covers the list.
                    TextTourView(content: TextTourContent.build(tour, locale: locale), header: AnyView(controlsRow)) { nodeID in
                        model.show(nodeID: nodeID)
                        model.showsTextTour = false
                    }
                } else {
                    // Immersive (redesign 05 §5): the picture is the hero on black; the bars use the dark palette so
                    // they blend into the stage instead of framing a small photo with white bands. The hotspot card
                    // (a sheet on `content`) keeps the system appearance.
                    VStack(spacing: 0) {
                        topBar(tour: tour, node: node)
                        main(tour: tour, node: node)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        bottomBar(tour: tour, node: node)
                    }
                    .background(Color.black.ignoresSafeArea())
                    .environment(\.colorScheme, .dark)
                }
            } else {
                VStack(spacing: 0) {
                    closeOnlyBar
                    EmptyStateView(title: TourStrings.noPoints, systemImage: "photo.on.rectangle")
                }
            }
        }
    }

    // MARK: Bars

    private var closeButton: some View {
        Button { dismiss() } label: {
            Label {
                Text(TourStrings.close).fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "xmark")
            }
            .frame(minWidth: HitArea.minimum, minHeight: HitArea.minimum)
        }
        .buttonStyle(NeutralButtonStyle())
        .accessibilityIdentifier("tourClose")
    }

    private var closeOnlyBar: some View {
        HStack {
            closeButton
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.xs)
        .background(Color.al.surface)
    }

    /// Close and the text-tour toggle side by side; stacked at accessibility text sizes so neither clips.
    private var controlsRow: some View {
        let buttonRow = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Spacing.s))
        return buttonRow {
            closeButton
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
            Button {
                model.showsTextTour.toggle()
            } label: {
                Label {
                    Text(model.showsTextTour ? TourStrings.photoView : TourStrings.textTour)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: model.showsTextTour ? "photo" : "text.justify.left")
                }
                .frame(minWidth: HitArea.minimum, minHeight: HitArea.minimum)
            }
            .buttonStyle(NeutralButtonStyle())
            .accessibilityIdentifier("tourTextToggle")
        }
    }

    private func topBar(tour: TourDetail, node: TourNode) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            controlsRow
            Text(TourStrings.stopTitle(node, locale: locale))
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.al.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("tourStopTitle")
                .accessibilityFocused($titleFocused)
                .onLongPressGesture(minimumDuration: 0.8) {
                    guard TourDebug.isAvailable else { return }
                    debugCoordinates.toggle()
                    debugTap = nil
                }
            FlowLayout(spacing: Spacing.xs) { labels(tour: tour, node: node) }
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.black)
    }

    @ViewBuilder
    private func labels(tour: TourDetail, node: TourNode) -> some View {
        TagLabel(text: TourStrings.kindLabel(tour.kind), systemImage: TourStrings.kindSymbol(tour.kind))
            .accessibilityIdentifier("tourKindLabel")
        if tour.isFixture {
            FixtureLabel()
        }
        if node.projection == .equirectangular && !model.showsTextTour {
            // A still picture, never live imagery (09 §6.1).
            TagLabel(text: TourStrings.panoramaImageLabel(capturedAt: node.capturedAt, locale: locale), systemImage: "pano")
                .accessibilityIdentifier("tourPanoramaLabel")
        }
        if case .samplePanorama = node.image, !model.showsTextTour {
            TagLabel(text: TourStrings.testPattern, systemImage: "grid")
                .accessibilityIdentifier("tourTestPatternLabel")
        } else if node.image.isSample && !model.showsTextTour {
            TagLabel(text: TourStrings.sampleImage, systemImage: "scribble")
                .accessibilityIdentifier("tourSampleLabel")
        }
        if debugCoordinates {
            TagLabel(text: "DEBUG · tap for x, y", systemImage: "scope")
        }
    }

    private func bottomBar(tour: TourDetail, node: TourNode) -> some View {
        VStack(spacing: Spacing.xs) {
            ForEach(node.links) { link in
                let target = tour.node(id: link.toNodeID)
                Button {
                    navigate { model.follow(link) }
                } label: {
                    Text(TourStrings.linkButton(link.label.resolved(for: locale)))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: HitArea.minimum)
                }
                .buttonStyle(NeutralButtonStyle())
                .accessibilityHint(Text(TourStrings.linkHint(target, locale: locale)))
                .accessibilityIdentifier("tourLink-\(link.id.uuidString.lowercased())")
            }
            if node.links.isEmpty {
                Text(TourStrings.noExits)
                    .font(.footnote)
                    .foregroundStyle(Color.al.inkSecondary)
                    .frame(maxWidth: .infinity, minHeight: HitArea.minimum)
            }
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.xs)
        .background(Color.black)
    }

    private func navigate(_ change: () -> Void) {
        if reduceMotion {
            change()
        } else {
            withAnimation(.easeInOut(duration: 0.3)) { change() }
        }
    }

    // MARK: Main area

    @ViewBuilder
    private func main(tour: TourDetail, node: TourNode) -> some View {
        if node.projection == .equirectangular {
            ZStack {
                panoramaStage(node: node)
                    .id(node.id)
                    .transition(reduceMotion ? .identity : .opacity)
            }
        } else if node.projection != .flat {
            // Partial (cylindrical) panoramas need their covered yaw/pitch range, which the model does not record yet,
            // so they keep the text fallback rather than being stretched over a sphere.
            panoramaFallback(tour: tour, node: node)
        } else {
            ZStack {
                stage(node: node)
                    .id(node.id)
                    .transition(reduceMotion ? .identity : .opacity)
            }
        }
    }

    @ViewBuilder
    private func panoramaStage(node: TourNode) -> some View {
        switch model.imagePhase {
        case .loaded(let image):
            PanoramaStage(
                node: node, image: image, camera: $model.panoramaCamera, debugCoordinates: debugCoordinates,
                onHotspot: { model.selectedHotspot = $0 },
                onLink: { link in navigate { model.follow(link) } }
            )
        case .loading, .failed:
            imageLayer(node: node)
        case .sample:
            // A flat sample drawing on a panorama node is a fixture error: show the stop as text.
            if let tour = model.tour { panoramaFallback(tour: tour, node: node) }
        }
    }

    private func panoramaFallback(tour: TourDetail, node: TourNode) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.m) {
                Label(node.projection == .cylindricalPartial ? TourStrings.partialPanoramaUnavailable : TourStrings.panoramaUnavailable, systemImage: "pano")
                    .font(.body)
                    .foregroundStyle(Color.al.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .alCard()
                TextTourStopView(stop: TextTourContent.stop(node, in: tour, locale: locale), onShowStop: nil)
            }
            .padding(Spacing.m)
        }
    }

    private func stage(node: TourNode) -> some View {
        GeometryReader { proxy in
            let pixels = node.image.pixelSize
            let fitted = TourImageGeometry.aspectFitRect(
                imageSize: CGSize(width: pixels.width, height: pixels.height),
                in: proxy.size
            )
            ZStack(alignment: .topLeading) {
                imageLayer(node: node)
                    .frame(width: fitted.width, height: fitted.height)
                    .position(x: fitted.midX, y: fitted.midY)
                    .accessibilitySortPriority(1000)
                if debugCoordinates {
                    debugTapLayer(node: node, fitted: fitted)
                }
                if model.imagePhase.isShowingImage {
                    markers(node: node, fitted: fitted)
                }
                if debugCoordinates, let tap = debugTap {
                    debugOverlay(tap, fitted: fitted)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func imageLayer(node: TourNode) -> some View {
        switch model.imagePhase {
        case .sample(let index):
            SampleSceneImage(index: index)
        case .loaded(let image):
            Image(uiImage: image)
                .resizable()
                .accessibilityLabel(Text(node.caption.resolved(for: locale)))
        case .loading:
            ProgressView { Text(TourStrings.loadingImage) }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed:
            ScrollView {
                VStack(spacing: Spacing.m) {
                    Image(systemName: "photo.badge.exclamationmark")
                        .font(.largeTitle)
                        .foregroundStyle(Color.al.ink)
                        .accessibilityHidden(true)
                    Text(TourStrings.imageFailed)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Color.al.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(TourStrings.imageFailedMessage)
                        .foregroundStyle(Color.al.inkSecondary)
                    Button {
                        Task { await model.retryImage() }
                    } label: {
                        Text(TourStrings.retry).frame(minWidth: HitArea.minimum, minHeight: HitArea.minimum)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.al.brand)
                    .foregroundStyle(Color.al.onBrand)
                    .accessibilityIdentifier("tourImageRetry")
                    Button { model.showsTextTour = true } label: {
                        Text(TourStrings.openTextTour).frame(minHeight: HitArea.minimum)
                    }
                    .buttonStyle(NeutralButtonStyle())
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(Spacing.m)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func markers(node: TourNode, fitted: CGRect) -> some View {
        AnchoredLayout(fitted: fitted) {
            // In-image link markers duplicate the bottom-bar buttons, so they are hidden from VoiceOver.
            ForEach(node.links) { link in
                if case .image(let x, let y) = link.anchor {
                    LinkMarker(label: link.label.resolved(for: locale)) { navigate { model.follow(link) } }
                        .layoutValue(key: AnchorPointKey.self, value: CGPoint(x: x, y: y))
                        .accessibilityHidden(true)
                }
            }
            ForEach(Array(node.hotspots.enumerated()), id: \.element.id) { index, hotspot in
                if case .image(let x, let y) = hotspot.anchor {
                    HotspotMarker(hotspot: hotspot, locale: locale) { model.selectedHotspot = hotspot }
                        .layoutValue(key: AnchorPointKey.self, value: CGPoint(x: x, y: y))
                        // Server reading order, after the image.
                        .accessibilitySortPriority(Double(node.hotspots.count - index))
                }
            }
        }
    }

    private func debugTapLayer(node: TourNode, fitted: CGRect) -> some View {
        Color.clear
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { location in
                guard let point = TourImageGeometry.normalizedPoint(viewPoint: location, in: fitted) else {
                    debugTap = nil
                    return
                }
                debugTap = point
                let readout = TourDebug.readout(point)
                TourDebug.logger.debug("tour anchor node=\(node.id.uuidString.lowercased(), privacy: .public) \(readout, privacy: .public)")
                print("TOUR-ANCHOR node=\(node.id.uuidString.lowercased()) {\"kind\":\"image\",\"x\":\(String(format: "%.3f", point.x)),\"y\":\(String(format: "%.3f", point.y))}")
            }
            .accessibilityHidden(true)
    }

    private func debugOverlay(_ tap: CGPoint, fitted: CGRect) -> some View {
        let point = TourImageGeometry.viewPoint(normalized: tap, in: fitted)
        return ZStack(alignment: .topLeading) {
            Image(systemName: "plus")
                .font(.title)
                .foregroundStyle(Color.al.ink)
                .position(point)
            Text(TourDebug.readout(tap))
                .font(.footnote.monospacedDigit())
                .foregroundStyle(Color.al.ink)
                .padding(Spacing.xs)
                .background(Color.al.surface, in: RoundedRectangle(cornerRadius: Radius.card))
                .padding(Spacing.xs)
                .accessibilityIdentifier("tourDebugReadout")
        }
        .allowsHitTesting(false)
    }
}

extension TourViewerModel.ImagePhase {
    var isShowingImage: Bool {
        switch self {
        case .loaded, .sample: true
        case .loading, .failed: false
        }
    }
}

// MARK: - Anchored layout

/// Normalised image position of a marker (x right, y down, 0…1).
struct AnchorPointKey: LayoutValueKey {
    static let defaultValue: CGPoint? = nil
}

/// Places each subview centred on its normalised anchor inside the fitted image rect, then moves it just enough to
/// keep the whole (≥ 44 pt) target inside the stage. Uses each subview's real size, so it stays correct at any
/// Dynamic Type size and after rotation.
struct AnchoredLayout: Layout {
    var fitted: CGRect

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let image = fitted.offsetBy(dx: bounds.minX, dy: bounds.minY)
        var placed: [CGRect] = []
        for subview in subviews {
            let maxWidth = max(HitArea.minimum, min(bounds.width * 0.6, 280))
            let size = subview.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
            let anchor = subview[AnchorPointKey.self] ?? CGPoint(x: 0.5, y: 0.5)
            let point = TourImageGeometry.viewPoint(normalized: anchor, in: image)
            var center = TourImageGeometry.clampedCenter(point, elementSize: size, in: bounds)
            center = Self.avoidingOverlap(center, size: size, placed: placed, in: bounds)
            placed.append(CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height))
            subview.place(at: center, anchor: .center, proposal: ProposedViewSize(size))
        }
    }

    /// Redesign (screenshot en-09-tour: a hotspot covered a link label): when a marker would overlap one already
    /// placed, move it just below (or, if that leaves the stage, just above) the marker it hits, up to a few times.
    /// Markers stay near their anchor; they are labels for a spot, not the spot itself, so a small offset is honest.
    static func avoidingOverlap(_ center: CGPoint, size: CGSize, placed: [CGRect], in bounds: CGRect) -> CGPoint {
        var center = center
        for _ in 0..<4 {
            let frame = CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height)
            guard let hit = placed.first(where: { $0.insetBy(dx: 2, dy: 2).intersects(frame) }) else { break }
            let below = hit.maxY + 6 + size.height / 2
            let above = hit.minY - 6 - size.height / 2
            center.y = below + size.height / 2 <= bounds.maxY ? below : above
            center = TourImageGeometry.clampedCenter(center, elementSize: size, in: bounds)
        }
        return center
    }
}

/// Wraps its subviews into rows (chips at any text size, 04 §7.2 "chip rows wrap").
struct FlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map { $0.width }.max() ?? 0
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for (index, size) in zip(row.indices, row.sizes) {
                subviews[index].place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var sizes: [CGSize] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for index in subviews.indices {
            var size = subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil))
            size.width = min(size.width, width)
            if !row.indices.isEmpty && row.width + spacing + size.width > width {
                rows.append(row)
                row = Row()
            }
            row.width += (row.indices.isEmpty ? 0 : spacing) + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
            row.sizes.append(size)
        }
        if !row.indices.isEmpty { rows.append(row) }
        return rows
    }
}

// MARK: - Markers

/// A hotspot: icon button with a short visible label (hidden at accessibility text sizes, where the icon stays and
/// the label is still spoken and usable with Voice Control). Never coloured by status.
struct HotspotMarker: View {
    let hotspot: Hotspot
    let locale: Locale
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let title = TourStrings.hotspotTitle(hotspot, locale: locale)
        let content = TextTourContent.point(hotspot, locale: locale)
        Button(action: action) {
            HStack(spacing: Spacing.xxs) {
                Image(systemName: TourStrings.hotspotSymbol(hotspot))
                    .accessibilityHidden(true)
                if !dynamicTypeSize.isAccessibilitySize {
                    Text(title)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.al.onAccent)
            .padding(.horizontal, Spacing.s)
            .frame(minWidth: HitArea.minimum, minHeight: HitArea.minimum)
            .background(Color.al.accent, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.al.onAccent, lineWidth: 2))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(([content.kindLine].compactMap { $0 } + content.facts).joined(separator: ", ")))
        .accessibilityHint(Text(TourStrings.openCardHint))
        .accessibilityInputLabels([Text(title)])
        .accessibilityIdentifier("tourHotspot-\(hotspot.id.uuidString.lowercased())")
    }
}

/// An in-image exit marker. Neutral colours only: a link is not evidence that the way is usable (09 §6.4).
struct LinkMarker: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(TourStrings.linkButton(label))
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.al.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Spacing.s)
                .frame(minWidth: HitArea.minimum, minHeight: HitArea.minimum)
                .background(Color.al.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.al.border, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        // Duplicates a bottom-bar button, so VoiceOver and the audit skip it.
        .accessibilityHidden(true)
    }
}

/// Small persistent label ("Photo walkthrough", "Sample image").
struct TagLabel: View {
    let text: String
    let systemImage: String

    var body: some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: systemImage).accessibilityHidden(true)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(Color.al.ink)
        .padding(.horizontal, Spacing.xs)
        .padding(.vertical, Spacing.xxs)
        .background(Color.al.canvas, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.al.border, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

/// Neutral bordered button: ink on canvas with a ≥ 3:1 border; never a status colour.
struct NeutralButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(Color.al.ink)
            .padding(.horizontal, Spacing.s)
            .background(Color.al.canvas.opacity(configuration.isPressed ? 0.6 : 1), in: RoundedRectangle(cornerRadius: Radius.card))
            .overlay(RoundedRectangle(cornerRadius: Radius.card).strokeBorder(Color.al.border, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: Radius.card))
    }
}

#Preview("Fixture walkthrough") {
    TourViewerView(tour: FixtureTours.walkthrough)
}

#Preview("360° test pattern") {
    TourViewerView(tour: FixtureTours.panoramaTestPattern)
}

#Preview("Load failure") {
    TourViewerView(tourID: FixtureTours.tourID)
        .environment(\.toursService, FakeToursService(behavior: .fail(.offline)))
}
