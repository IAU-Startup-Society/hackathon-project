import DesignSystem
import SpatialKit
import SwiftUI

/// "Show measurements": live numbers measured by the running app (not targets), compute-unit choice and an on-device
/// benchmark. Values are also written to the metrics file (LiveMetricsRecorder). Technical labels stay in English
/// (engineering panel, docs/live-2/05).
struct LiveDiagnosticsPanel: View {
    @Bindable var live: LiveLensController

    var body: some View {
        let s = live.pipeline.stats
        VStack(alignment: .leading, spacing: 2) {
            line("camera", "\(f1(s.cameraFPS)) fps · late \(s.lateCameraFrames)")
            line("model", "\(f0(s.inferenceMs)) ms (p90 \(f0(s.inferenceMsP90))) · \(f1(s.inferencePerSecond))/s · every \(f0(s.inferenceInterval * 1000)) ms")
            line("capture→result", "p50 \(f0(s.endToEndMsP50)) · p90 \(f0(s.endToEndMsP90)) ms")
            line("tracks", "created \(s.tracksCreated) · state changes \(s.stateChanges) · shown \(live.pipeline.items.count)")
            line("floor", "measured \(s.groundMeasured) · estimated \(s.groundEstimated) · image \(s.groundImageOnly) · none \(s.groundNone)")
            line("device", "\(LiveMetricsRecorder.memoryFootprintMB().map { f0($0) } ?? "?") MB · thermal \(["nominal", "fair", "serious", "critical"][min(3, s.thermal.rawValue)])")
            line("cloud", "\(live.cloudCalls) calls · p50 \(Percentile.of(live.cloudLatencies.map(Double.init), 0.5).map { f0($0) } ?? "–") ms · errors \(live.cloudErrors.values.reduce(0, +))")
            line("units", s.computeUnits + " · " + s.modelName)
            if let file = live.metricsFileName { line("file", file) }
            HStack {
                Menu("Compute units") {
                    ForEach(LiveVisionPipeline.computeUnitChoices, id: \.name) { c in
                        Button(c.name) { live.pipeline.setComputeUnits(c.name) }
                    }
                }
                Button(live.pipeline.isBenchmarking ? "Benchmarking…" : "Benchmark") {
                    Task { await live.pipeline.runBenchmark() }
                }
                .disabled(live.pipeline.isBenchmarking)
            }
            .font(.caption2.weight(.semibold))
            ForEach(live.pipeline.benchmarkResults) { r in
                line(r.units, r.error ?? "median \(f1(r.medianMs)) · p90 \(f1(r.p90Ms)) ms · first \(f0(r.loadMs)) ms · n=\(r.runs)")
            }
        }
        .font(.system(.caption2, design: .monospaced))
        .padding(Spacing.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.black.opacity(0.72), in: RoundedRectangle(cornerRadius: Radius.card))
        .foregroundStyle(.white)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("lens.live.diagnostics")
    }

    private func line(_ k: String, _ v: String) -> some View {
        Text("\(k): ").bold() + Text(v)
    }

    private func f0(_ v: Double) -> String { String(format: "%.0f", v) }
    private func f1(_ v: Double) -> String { String(format: "%.1f", v) }
}

/// What the on-device model is, what it can and cannot recognise, and its licence (Apache-2.0 attribution).
struct LiveAboutSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var notice: String?

    var body: some View {
        NavigationStack {
            List {
                Section(L("On-device model")) {
                    Text("DETR ResNet-50 (semantic segmentation), Core ML conversion by Apple — F16, 8-bit palettised")
                    Text(L("Runs on this phone. Camera frames used for on-device detection do not leave the phone."))
                }
                Section(L("Recognised on the phone")) {
                    Text(L("Chairs, sofas, benches, tables, backpacks and handbags, suitcases, cardboard, plant pots, bicycles, people, stairs, doors, and the floor. Other things standing on the floor are shown as “Object”."))
                }
                Section(L("Not recognised on the phone")) {
                    Text(L("Cables, thresholds, curbs, ramps, handrails, narrow passages, wet or uneven surfaces. Cloud descriptions may mention some of them, without an outline. Nothing shown does not mean nothing is there."))
                }
                Section(L("Licence")) {
                    Text(L("Apache License 2.0. Upstream: facebookresearch/detr (Copyright 2020 - present, Facebook, Inc.); paper: Carion et al., End-to-End Object Detection with Transformers (2020)."))
                    if let notice {
                        Text(notice).font(.system(.caption2, design: .monospaced)).textSelection(.enabled)
                    }
                }
            }
            .navigationTitle(L("Live detection"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("Done")) { dismiss() } } }
            .task {
                if let url = Bundle.main.url(forResource: "THIRD-PARTY-NOTICES", withExtension: "txt") {
                    notice = try? String(contentsOf: url, encoding: .utf8)
                }
            }
        }
    }
}
