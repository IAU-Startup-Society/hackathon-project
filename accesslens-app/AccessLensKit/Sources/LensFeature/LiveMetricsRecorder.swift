import Darwin
import Foundation
import SpatialKit
import UIKit

/// Device measurements for docs/live-2/05 (iPhone validation). Writes one JSON line every 2 s to
/// `Documents/LiveMetrics/live-<start>.jsonl` (numbers and class labels only — no images, no location) while
/// "Show measurements" is on, or always with the launch argument `-ALLiveMetrics YES`. Keeps the newest 20 files.
/// Pull from a connected phone with:
/// `xcrun devicectl device copy from --device <id> --domain-type appDataContainer --domain-identifier <bundle id> --source Documents/LiveMetrics --destination <dir>`
@MainActor
final class LiveMetricsRecorder {
    private let url: URL?
    private let started = Date()
    private let startUptime = ProcessInfo.processInfo.systemUptime
    private let startBattery: Float
    private var lastSample: TimeInterval = 0
    private var handle: FileHandle?
    private(set) var samples = 0

    var fileName: String? { url?.lastPathComponent }

    init() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        startBattery = UIDevice.current.batteryLevel
        let fm = FileManager.default
        guard let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first else { url = nil; return }
        let dir = docs.appendingPathComponent("LiveMetrics", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        if let old = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil).filter({ $0.pathExtension == "jsonl" }).sorted(by: { $0.lastPathComponent < $1.lastPathComponent }),
           old.count >= 20 {
            for f in old.prefix(old.count - 19) { try? fm.removeItem(at: f) }
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss"
        let file = dir.appendingPathComponent("live-\(f.string(from: started)).jsonl")
        fm.createFile(atPath: file.path, contents: nil)
        url = file
        handle = try? FileHandle(forWritingTo: file)
    }

    static var forcedOn: Bool { UserDefaults.standard.bool(forKey: "ALLiveMetrics") }

    /// Physical memory footprint of the app (what Xcode's memory gauge shows), MB.
    static func memoryFootprintMB() -> Double? {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return kr == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : nil
    }

    func sampleIfDue(_ c: LiveLensController) {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastSample >= 2, let handle else { return }
        lastSample = now
        let s = c.pipeline.stats
        let battery = UIDevice.current.batteryLevel
        var row: [String: Any] = [
            "t": round((now - startUptime) * 10) / 10,
            "status": String(describing: c.status),
            "tracking": c.pipeline.trackingState.rawValue,
            "model": s.modelName, "computeUnits": s.computeUnits,
            "cameraFPS": round(s.cameraFPS * 10) / 10, "lateCameraFrames": s.lateCameraFrames,
            "inferenceMs": round(s.inferenceMs), "inferenceMsP90": round(s.inferenceMsP90), "totalMs": round(s.totalMs),
            "inferencePerSecond": s.inferencePerSecond, "inferenceInterval": round(s.inferenceInterval * 1000),
            "e2eMsP50": round(s.endToEndMsP50), "e2eMsP90": round(s.endToEndMsP90),
            "framesAnalysed": s.framesAnalysed, "tracksCreated": s.tracksCreated, "stateChanges": s.stateChanges,
            "ground": ["measured": s.groundMeasured, "estimated": s.groundEstimated, "imageOnly": s.groundImageOnly, "none": s.groundNone],
            "thermal": ["nominal", "fair", "serious", "critical"][min(3, s.thermal.rawValue)],
            "battery": battery < 0 ? NSNull() : battery as Any,
            "batteryDropSinceStart": (battery < 0 || startBattery < 0) ? NSNull() : (startBattery - battery) as Any,
            "lowPowerMode": ProcessInfo.processInfo.isLowPowerModeEnabled,
            "cloud": String(describing: c.cloud), "cloudCalls": c.cloudCalls, "cloudErrors": c.cloudErrors,
            "cloudLatencyMsP50": Percentile.of(c.cloudLatencies.map(Double.init), 0.5) as Any? ?? NSNull(),
            "cloudLatencyMsP90": Percentile.of(c.cloudLatencies.map(Double.init), 0.9) as Any? ?? NSNull(),
            "profile": c.needs.profileName ?? "none",
            "items": c.pipeline.items.map { i -> [String: Any] in
                var d: [String: Any] = ["id": i.id, "class": i.track.objectClass.rawValue, "label": i.track.label,
                                        "state": i.track.assessment?.state.rawValue ?? "none",
                                        "geometry": i.track.assessment?.geometry.rawValue ?? "none",
                                        "hits": i.track.hits, "floorContact": round(i.track.instance.floorContact * 100) / 100]
                if let f = i.track.assessment?.forwardM { d["forwardM"] = round(f * 100) / 100 }
                if let l = i.track.assessment?.lateralM { d["lateralM"] = round(l * 100) / 100 }
                if let sem = i.track.semantic { d["cloud"] = sem.category + "/" + sem.pathRelation.rawValue }
                return d
            },
            "cloudOnly": c.pipeline.cloudOnly.map(\.observation.category),
        ]
        if let mem = Self.memoryFootprintMB() { row["memoryMB"] = round(mem) }
        guard JSONSerialization.isValidJSONObject(row), var data = try? JSONSerialization.data(withJSONObject: row, options: [.sortedKeys]) else { return }
        data.append(0x0A)
        try? handle.write(contentsOf: data)
        samples += 1
    }

    func close() {
        try? handle?.close()
        handle = nil
    }
}
