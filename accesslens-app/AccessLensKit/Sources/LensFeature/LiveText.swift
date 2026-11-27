import Domain
import Foundation
import SpatialKit

/// Words for Live 2.0 (EN/TR in Localizable.xcstrings). Model output is coded; every sentence is written here.
/// Wording rule (docs/live-2/06): never "safe", "clear" or "accessible"; "estimated path", not "your route".
enum LiveText {
    static func objectName(_ c: LiveObjectClass) -> String {
        switch c {
        case .chair: L("Chair")
        case .table: L("Table")
        case .sofa: L("Sofa")
        case .bench: L("Bench")
        case .bag: L("Bag")
        case .luggage: L("Luggage")
        case .box: L("Box")
        case .cart: L("Cart")
        case .bin: L("Bin")
        case .bicycle: L("Bicycle")
        case .plantPot: L("Plant pot")
        case .person: L("Person")
        case .stairs: L("Stairs")
        case .door: L("Door")
        case .column: L("Post or column")
        case .unknownObject: L("Object")
        }
    }

    /// Cloud category code → name (falls back to "Object").
    static func cloudCategoryName(_ code: String) -> String {
        switch code {
        case "chair": L("Chair")
        case "table": L("Table")
        case "sofa": L("Sofa")
        case "bench": L("Bench")
        case "bag": L("Bag")
        case "luggage": L("Luggage")
        case "box": L("Box")
        case "cart": L("Cart")
        case "bin": L("Bin")
        case "bicycle": L("Bicycle")
        case "scooter": L("Scooter")
        case "plant_pot": L("Plant pot")
        case "sign_board": L("Sign on a stand")
        case "cone_or_barrier": L("Cone or barrier")
        case "cable": L("Cable on the floor")
        case "clothing_rack": L("Clothing rack")
        case "person": L("Person")
        case "stairs": L("Stairs")
        case "step": L("Step")
        case "threshold": L("Threshold")
        case "curb": L("Curb")
        case "ramp": L("Ramp")
        case "door": L("Door")
        case "elevator": L("Elevator")
        case "handrail": L("Handrail")
        case "column": L("Post or column")
        case "narrow_passage": L("Narrow passage")
        case "uneven_surface": L("Uneven surface")
        case "wet_surface": L("Wet surface")
        case "level_change": L("Level change")
        default: L("Object")
        }
    }

    /// Name shown for a track: cloud category when present (more specific), else the on-device class.
    static func name(_ t: LiveTrack) -> String {
        if let s = t.semantic, s.category != "unknown_object", s.category != "other_object" { return cloudCategoryName(s.category) }
        return objectName(t.objectClass)
    }

    static func stateText(_ a: Assessment) -> String {
        switch a.state {
        case .observedObstruction: L("in the estimated path")
        case .potentialBarrier:
            if a.has(.atPathEdge) { L("at the edge of the estimated path") }
            else if a.has(.levelChangeNeedsStepFree) || a.has(.levelChange) { L("level change ahead") }
            else { L("possibly in the way") }
        case .positiveFeature: L("may help — check on site")
        case .outsideEstimatedPath: L("outside the estimated path")
        case .unknown: L("position unclear")
        }
    }

    /// Short label on the camera view: "Chair · in the estimated path · ~1.4 m".
    static func label(_ item: LiveRenderItem) -> String {
        guard let a = item.track.assessment else { return name(item.track) }
        var parts = [name(item.track), stateText(a)]
        if let f = a.forwardM, a.geometry == .measuredPlane || a.geometry == .estimatedPlane {
            parts.append(L("about \(String(format: "%.1f", f)) m"))
        }
        return parts.joined(separator: " · ")
    }

    /// Longer explanation for the summary and VoiceOver.
    static func explanation(_ a: Assessment, needs: MobilityNeeds) -> String {
        var s: [String] = []
        if a.has(.levelChangeNeedsStepFree) { s.append(L("Your profile needs step-free access.")) }
        if a.has(.personMoving) { s.append(L("People move; check again.")) }
        if a.has(.doorAhead) { s.append(L("How it opens and its width are not measured.")) }
        switch a.geometry {
        case .measuredPlane: s.append(L("Position measured against the floor (approximate)."))
        case .estimatedPlane: s.append(L("Position roughly estimated from the floor."))
        case .imageOnly: s.append(L("Position judged from the image only; distance unknown."))
        case .none: s.append(L("Not enough information about where it is."))
        }
        if a.has(.unknownCategory) { s.append(L("What it is is unclear.")) }
        if a.has(.trackingLimited) { s.append(L("Tracking is limited.")) }
        s.append(L("Clearance is not measured."))
        if needs.widthIsPersonal {
            s.append(L("Path width from your profile: \(Int((needs.corridorWidthM * 100).rounded())) cm."))
        } else {
            s.append(L("Estimated path width: \(Int((needs.corridorWidthM * 100).rounded())) cm (not your measurement)."))
        }
        s.append(L("Direction estimated from where the camera points."))
        return s.joined(separator: " ")
    }

    static func spokenAlert(_ item: LiveRenderItem) -> String {
        L("\(name(item.track)) in the estimated path")
    }

    static func statusTitle(_ s: LiveLensController.Status) -> String {
        switch s {
        case .starting: L("Starting…")
        case .live: L("LIVE")
        case .liveLocalOnly: L("LIVE · on-device only")
        case .liveCloudLimited: L("LIVE · cloud limited")
        case .cloudOnly: L("LIMITED · cloud only")
        case .paused: L("PAUSED")
        case .trackingLimited: L("LIVE · tracking limited")
        case .unavailable(.noAR): L("Live scanning unavailable")
        case .unavailable(.noModelNoCloud): L("Live detection not installed")
        case .unavailable(.modelFailed): L("On-device detection failed")
        case .unavailable(.overheated): L("Paused: phone is hot")
        }
    }

    static func statusDetail(_ s: LiveLensController.Status, cloud: LiveLensController.CloudState) -> String? {
        switch s {
        case .trackingLimited: return L("Move the phone slowly.")
        case .cloudOnly: return L("On-device detection isn't installed. Cloud hints every few seconds are approximate boxes.")
        case .unavailable(.noAR): return L("This device can't run live AR scanning. Use photo mode.")
        case .unavailable(.noModelNoCloud): return L("On-device detection isn't installed and cloud analysis is off.")
        case .unavailable(.overheated): return L("Let the phone cool down.")
        case .liveCloudLimited:
            switch cloud {
            case .offline: return L("No connection: on-device detection continues; cloud descriptions are paused.")
            case .rateLimited: return L("Cloud analysis limit reached for now; on-device detection continues.")
            case .budgetExceeded: return L("Cloud analysis is paused for today; on-device detection continues.")
            default: return L("Cloud analysis is unavailable; on-device detection continues.")
            }
        default: return nil
        }
    }

    static func templateName(_ key: ProfileTemplateKey) -> String {
        switch key {
        case .manualWheelchair: L("Manual wheelchair")
        case .poweredWheelchair: L("Power wheelchair")
        case .walkerRollator: L("Walker or rollator")
        case .cane: L("Cane")
        case .crutches: L("Crutches")
        case .limitedStaminaBalance: L("Limited stamina or balance")
        case .stroller: L("Stroller")
        case .custom: L("Custom")
        }
    }
}
