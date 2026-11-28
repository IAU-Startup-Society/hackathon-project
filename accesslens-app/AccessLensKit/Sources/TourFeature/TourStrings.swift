import Domain
import Foundation

/// User-facing text of the tour viewer. Every string lives in this module's `Localizable.xcstrings` (en + tr).
/// Plain language (04 §10). Nothing here may call a tour link or route accessible or passable (09 §6.4).
enum TourStrings {
    // MARK: Tour kind (persistent label, 09 §6.1)

    static func kindLabel(_ kind: TourKind) -> String {
        switch kind {
        case .photoWalkthrough: String(localized: "Photo walkthrough", bundle: .module, comment: "Tour type label, always visible")
        case .panorama360: String(localized: "360° tour", bundle: .module, comment: "Tour type label, always visible")
        case .mesh3D: String(localized: "3D model", bundle: .module, comment: "Tour type label, always visible")
        case .unknown: String(localized: "Tour", bundle: .module, comment: "Tour type label for an unknown type")
        }
    }

    static func kindSymbol(_ kind: TourKind) -> String {
        switch kind {
        case .panorama360: "pano"
        case .mesh3D: "cube"
        default: "photo.on.rectangle"
        }
    }

    // MARK: Stops

    static func stopPosition(_ number: Int, of count: Int) -> String {
        String(localized: "Stop \(number) of \(count)", bundle: .module, comment: "Position of the current stop in the tour")
    }

    static func stopTitle(_ node: TourNode, locale: Locale) -> String {
        String(
            localized: "Stop \(node.summary.stopNumber) of \(node.summary.stopCount) · \(node.caption.resolved(for: locale))",
            bundle: .module,
            comment: "Viewer title: stop position and the stop's caption"
        )
    }

    static func stopCount(_ count: Int) -> String {
        String(localized: "\(count) stops", bundle: .module, comment: "Number of stops in a tour")
    }

    static func floor(_ label: String) -> String {
        String(localized: "Floor: \(label)", bundle: .module, comment: "Floor of a tour stop")
    }

    static func checkpoint(_ name: String) -> String {
        String(localized: "Checkpoint: \(name)", bundle: .module, comment: "Named point of the place where a tour stop was taken")
    }

    // MARK: Links (never evidence of a usable route — 09 §6.4)

    static func linkButton(_ label: String) -> String {
        String(localized: "\(label) →", bundle: .module, comment: "Button that moves to the next stop of the tour, e.g. 'To the corridor →'")
    }

    static func linkHint(_ target: TourNode?, locale: Locale) -> String {
        guard let target else { return String(localized: "Moves to another stop of the tour.", bundle: .module) }
        return String(
            localized: "Shows stop \(target.summary.stopNumber): \(target.caption.resolved(for: locale)).",
            bundle: .module,
            comment: "VoiceOver hint of a tour link button"
        )
    }

    static func exitLine(_ label: String, target: TourNode?, locale: Locale) -> String {
        guard let target else { return linkButton(label) }
        return String(
            localized: "\(label) → stop \(target.summary.stopNumber): \(target.caption.resolved(for: locale))",
            bundle: .module,
            comment: "An exit in the text tour: link label, then the stop it leads to"
        )
    }

    static let linksDisclaimer = String(
        localized: "Exits show where the next photo was taken. They don't show whether you can get there.",
        bundle: .module,
        comment: "Tour links are not evidence that a route can be used"
    )

    // MARK: Hotspots

    static func hotspotTitle(_ hotspot: Hotspot, locale: Locale) -> String {
        if let label = hotspot.label { return label.resolved(for: locale) }
        if let observation = hotspot.observation { return featureName(observation.feature) }
        return String(localized: "Information", bundle: .module, comment: "Title of an info point without its own label")
    }

    static func hotspotSymbol(_ hotspot: Hotspot) -> String {
        guard hotspot.kind == .observation, let feature = hotspot.observation?.feature else { return "info.circle" }
        switch feature {
        case .door, .entrance: return "door.left.hand.open"
        case .stairs, .step: return "stairs"
        case .seating: return "chair"
        case .elevator, .platformLift, .escalator: return "arrow.up.arrow.down"
        case .obstruction: return "shippingbox"
        case .handrail: return "hand.raised"
        case .accessibleParking: return "car"
        default: return "eye"
        }
    }

    static let openCardHint = String(localized: "Opens the details of this point.", bundle: .module, comment: "VoiceOver hint of a hotspot")
    static let infoPoint = String(localized: "Information point", bundle: .module, comment: "Kind of a hotspot that only carries a note")
    static let communityDisclaimer = String(localized: "Community observation, not an official inspection", bundle: .module)

    static func featureName(_ feature: HotspotObservation.Feature) -> String {
        switch feature {
        case .entrance: String(localized: "Entrance", bundle: .module, comment: "Feature type")
        case .stairs: String(localized: "Stairs", bundle: .module, comment: "Feature type")
        case .step: String(localized: "Step", bundle: .module, comment: "Feature type")
        case .threshold: String(localized: "Threshold", bundle: .module, comment: "Feature type")
        case .ramp: String(localized: "Ramp", bundle: .module, comment: "Feature type")
        case .curbRamp: String(localized: "Curb ramp", bundle: .module, comment: "Feature type")
        case .raisedCurb: String(localized: "Raised curb", bundle: .module, comment: "Feature type")
        case .door: String(localized: "Door", bundle: .module, comment: "Feature type")
        case .handrail: String(localized: "Handrail", bundle: .module, comment: "Feature type")
        case .elevator: String(localized: "Elevator", bundle: .module, comment: "Feature type")
        case .platformLift: String(localized: "Platform lift", bundle: .module, comment: "Feature type")
        case .escalator: String(localized: "Escalator", bundle: .module, comment: "Feature type")
        case .passage: String(localized: "Passage", bundle: .module, comment: "Feature type")
        case .passageNarrowing: String(localized: "Narrow passage", bundle: .module, comment: "Feature type")
        case .surface: String(localized: "Floor surface", bundle: .module, comment: "Feature type")
        case .obstruction: String(localized: "Obstruction", bundle: .module, comment: "Feature type")
        case .seating: String(localized: "Seating", bundle: .module, comment: "Feature type")
        case .accessibleRestroom: String(localized: "Accessible restroom", bundle: .module, comment: "Feature type")
        case .accessibleParking: String(localized: "Accessible parking", bundle: .module, comment: "Feature type")
        case .routeCheck: String(localized: "Route check", bundle: .module, comment: "Feature type")
        case .placeSurvey: String(localized: "Place survey", bundle: .module, comment: "Feature type")
        case .unknown: String(localized: "Observation", bundle: .module, comment: "Feature type not known to this app version")
        }
    }

    /// Key facts of an observation, in a fixed order. Unknown codes are skipped rather than guessed.
    static func facts(_ attributes: HotspotObservation.Attributes) -> [String] {
        var facts: [String] = []
        if let count = attributes.visibleStepCount {
            facts.append(String(localized: "\(count) steps visible", bundle: .module, comment: "Number of steps seen in the photo"))
        }
        if attributes.allStepsVisible == false {
            facts.append(String(localized: "Not all steps are visible in the photo", bundle: .module))
        }
        if let left = attributes.handrailLeft.flatMap(handrailState) {
            facts.append(String(localized: "Left handrail: \(left)", bundle: .module))
        }
        if let right = attributes.handrailRight.flatMap(handrailState) {
            facts.append(String(localized: "Right handrail: \(right)", bundle: .module))
        }
        if let sides = attributes.sides.flatMap(sidesText) { facts.append(sides) }
        if let door = attributes.doorOperation.flatMap(doorText) { facts.append(door) }
        if let condition = attributes.condition.flatMap(conditionText) { facts.append(condition) }
        if let kind = attributes.obstructionKind.flatMap(obstructionText) { facts.append(kind) }
        if let blocks = attributes.blocksPassage.flatMap(blocksText) { facts.append(blocks) }
        if let stepFree = stepFreeText(attributes.stepFreeRoute, via: attributes.via) { facts.append(stepFree) }
        switch attributes.status {
        case "operational": facts.append(String(localized: "Working when observed", bundle: .module, comment: "Elevator or lift status"))
        case "out_of_service": facts.append(String(localized: "Out of service when observed", bundle: .module, comment: "Elevator or lift status"))
        default: break
        }
        if attributes.designated == "yes" {
            facts.append(String(localized: "Marked as an accessible restroom", bundle: .module))
        }
        if attributes.clear == "yes" {
            facts.append(String(localized: "A person checked it: the way was clear", bundle: .module, comment: "Route check observation, a person's statement"))
        }
        if let levels = attributes.levelCount {
            facts.append(String(localized: "\(levels) levels", bundle: .module, comment: "Number of floors in a place survey"))
        }
        if attributes.accessibleRestroomAbsent == true {
            facts.append(String(localized: "No accessible restroom found", bundle: .module))
        }
        if attributes.seatingAbsent == true {
            facts.append(String(localized: "No seating found", bundle: .module))
        }
        return facts
    }

    /// A person's answer to the step-free question at an entrance (an observation fact, not a tour link).
    private static func stepFreeText(_ answer: String?, via: String?) -> String? {
        switch answer {
        case "yes":
            if let via = via.flatMap(viaText) {
                return String(localized: "Step-free route: yes, via \(via)", bundle: .module, comment: "e.g. 'Step-free route: yes, via ramp'")
            }
            return String(localized: "Step-free route: yes", bundle: .module)
        case "no":
            return String(localized: "Step-free route: no", bundle: .module)
        default:
            return nil
        }
    }

    private static func viaText(_ code: String) -> String? {
        switch code {
        case "level": String(localized: "level entry", bundle: .module, comment: "Step-free route via: no step at all")
        case "ramp": String(localized: "ramp", bundle: .module, comment: "Step-free route via")
        case "platform_lift": String(localized: "platform lift", bundle: .module, comment: "Step-free route via")
        case "elevator": String(localized: "elevator", bundle: .module, comment: "Step-free route via")
        default: nil
        }
    }

    private static func handrailState(_ code: String) -> String? {
        switch code {
        case "present": String(localized: "present", bundle: .module, comment: "Handrail state")
        case "absent": String(localized: "none", bundle: .module, comment: "Handrail state: no handrail")
        case "not_visible": String(localized: "not visible in the photo", bundle: .module, comment: "Handrail state")
        default: nil
        }
    }

    private static func sidesText(_ code: String) -> String? {
        switch code {
        case "left": String(localized: "On the left side", bundle: .module)
        case "right": String(localized: "On the right side", bundle: .module)
        case "both": String(localized: "On both sides", bundle: .module)
        case "unclear": String(localized: "Side unclear", bundle: .module)
        default: nil
        }
    }

    private static func doorText(_ code: String) -> String? {
        switch code {
        case "automatic_sliding": String(localized: "Automatic sliding door", bundle: .module)
        case "automatic_swing": String(localized: "Automatic swing door", bundle: .module)
        case "powered_button": String(localized: "Door with an opening button", bundle: .module)
        case "manual_swing": String(localized: "Manual swing door", bundle: .module)
        case "manual_sliding": String(localized: "Manual sliding door", bundle: .module)
        case "revolving": String(localized: "Revolving door", bundle: .module)
        case "unclear": String(localized: "Door type unclear", bundle: .module)
        default: nil
        }
    }

    private static func conditionText(_ code: String) -> String? {
        switch code {
        case "firm_even": String(localized: "Surface looks firm and even", bundle: .module)
        case "uneven": String(localized: "Surface looks uneven", bundle: .module)
        case "loose": String(localized: "Surface looks loose", bundle: .module)
        case "damaged": String(localized: "Surface looks damaged", bundle: .module)
        case "wet": String(localized: "Surface looks wet", bundle: .module)
        case "unclear": String(localized: "Surface condition unclear", bundle: .module)
        default: nil
        }
    }

    private static func obstructionText(_ code: String) -> String? {
        switch code {
        case "bin": String(localized: "Obstruction: bin", bundle: .module)
        case "furniture": String(localized: "Obstruction: furniture", bundle: .module)
        case "vehicle": String(localized: "Obstruction: vehicle", bundle: .module)
        case "construction": String(localized: "Obstruction: building work", bundle: .module)
        case "goods": String(localized: "Obstruction: goods", bundle: .module)
        case "other": String(localized: "Obstruction: other", bundle: .module)
        default: nil
        }
    }

    private static func blocksText(_ code: String) -> String? {
        switch code {
        case "fully": String(localized: "Blocks the way completely", bundle: .module)
        case "partially": String(localized: "Blocks part of the way", bundle: .module)
        case "unclear": String(localized: "Unclear how much of the way it blocks", bundle: .module)
        default: nil
        }
    }

    // MARK: Trust

    static func tier(_ level: HotspotObservation.VerificationLevel) -> String {
        switch level {
        case .none: String(localized: "Not confirmed yet", bundle: .module, comment: "Verification tier")
        case .contributorConfirmed: String(localized: "Confirmed by the contributor", bundle: .module, comment: "Verification tier")
        case .communityCorroborated: String(localized: "Confirmed by several community members", bundle: .module, comment: "Verification tier")
        case .professionallyVerified: String(localized: "Checked by a trained verifier", bundle: .module, comment: "Verification tier")
        case .unknown: String(localized: "Verification level unknown", bundle: .module, comment: "Verification tier")
        }
    }

    static func observedDate(_ date: Date, locale: Locale) -> String {
        let formatted = date.formatted(Date.FormatStyle(date: .long, time: .omitted).locale(locale))
        return String(localized: "Observed \(formatted)", bundle: .module, comment: "Date an observation was made")
    }

    // MARK: Labels and states

    static let sampleImage = String(localized: "Sample image", bundle: .module, comment: "Label on drawn fixture images that are not photos")
    static let sampleImageDescription = String(
        localized: "Sample image: a simple drawing, not a photo of a real place",
        bundle: .module,
        comment: "VoiceOver description of a drawn fixture image"
    )
    static let close = String(localized: "Close", bundle: .module)
    static let done = String(localized: "Done", bundle: .module)
    static let textTour = String(localized: "Text tour", bundle: .module, comment: "Button that shows the whole tour as text")
    static let photoView = String(localized: "Photos", bundle: .module, comment: "Button that goes back from the text tour to the photos")
    static let showStopPhoto = String(localized: "Show this stop", bundle: .module, comment: "Text tour button that opens the photo of a stop")
    static let loadingTour = String(localized: "Loading tour…", bundle: .module)
    static let loadingImage = String(localized: "Loading image…", bundle: .module)
    static let tourFailed = String(localized: "Couldn't load the tour", bundle: .module)
    static let imageFailed = String(localized: "Couldn't load this photo", bundle: .module)
    static let imageFailedMessage = String(localized: "The text tour still has everything at this stop.", bundle: .module)
    static let retry = String(localized: "Retry", bundle: .module)
    static let openTextTour = String(localized: "Open the text tour", bundle: .module)
    static let panoramaUnavailable = String(
        localized: "360° viewer not available in this version. Here is this stop as text.",
        bundle: .module,
        comment: "Shown for a panorama stop instead of the image"
    )
    static let partialPanoramaUnavailable = String(
        localized: "Partial panoramas can't be shown in this version: the angle they cover isn't recorded. Here is this stop as text.",
        bundle: .module,
        comment: "Shown for a partial (cylindrical) panorama stop instead of the image"
    )

    // MARK: 360° viewer

    /// Persistent label of a 360° stop: a still image, never live imagery.
    static func panoramaImageLabel(capturedAt: Date?, locale: Locale) -> String {
        guard let capturedAt else {
            return String(localized: "360° still image · capture date unknown", bundle: .module, comment: "Label on a 360° tour stop whose capture date is not recorded")
        }
        let formatted = capturedAt.formatted(Date.FormatStyle(date: .long, time: .omitted).locale(locale))
        return String(localized: "360° still image · captured \(formatted)", bundle: .module, comment: "Label on a 360° tour stop, e.g. '360° still image · captured 27 November 2026'")
    }

    static let testPattern = String(localized: "Test pattern", bundle: .module, comment: "Label on drawn 360° test patterns that are not photos")
    static let testPatternDescription = String(
        localized: "Test pattern: a drawn grid for checking the 360° viewer, not a photo of a real place",
        bundle: .module,
        comment: "VoiceOver description of a drawn 360° test pattern"
    )

    static func panoramaImageDescription(_ caption: String) -> String {
        String(localized: "360° image: \(caption)", bundle: .module, comment: "VoiceOver label of a 360° stop image, with the stop caption")
    }

    static let panoramaHint = String(
        localized: "Swipe up or down to look right or left. More directions are in the actions.",
        bundle: .module,
        comment: "VoiceOver hint of the adjustable 360° image"
    )
    static let lookLeft = String(localized: "Look left", bundle: .module, comment: "360° viewer control")
    static let lookRight = String(localized: "Look right", bundle: .module, comment: "360° viewer control")
    static let lookUp = String(localized: "Look up", bundle: .module, comment: "360° viewer control")
    static let lookDown = String(localized: "Look down", bundle: .module, comment: "360° viewer control")
    static let zoomIn = String(localized: "Zoom in", bundle: .module, comment: "360° viewer accessibility action")
    static let zoomOut = String(localized: "Zoom out", bundle: .module, comment: "360° viewer accessibility action")
    static let recenter = String(localized: "Recenter", bundle: .module, comment: "360° viewer control: back to the stop's start view")
    static let motionLook = String(localized: "Look around by moving the phone", bundle: .module, comment: "360° viewer toggle, off by default")
    static let motionLookReduceMotion = String(
        localized: "Off while Reduce Motion is on.",
        bundle: .module,
        comment: "Hint of the disabled move-the-phone toggle"
    )

    static func openPoint(_ title: String) -> String {
        String(localized: "Open point: \(title)", bundle: .module, comment: "VoiceOver action on the 360° image that opens a hotspot card")
    }

    /// Where the 360° view faces, relative to the stop's start view, e.g. "Facing 90° right of the start view".
    static func panoramaHeading(relativeYawDeg: Double, pitchDeg: Double) -> String {
        let yaw = Int(relativeYawDeg.rounded())
        let direction: String
        switch yaw {
        case 0: direction = String(localized: "Facing the start view", bundle: .module, comment: "360° viewer heading")
        case 180, -180: direction = String(localized: "Facing away from the start view", bundle: .module, comment: "360° viewer heading")
        case 1...: direction = String(localized: "Facing \(yaw)° right of the start view", bundle: .module, comment: "360° viewer heading")
        default: direction = String(localized: "Facing \(-yaw)° left of the start view", bundle: .module, comment: "360° viewer heading")
        }
        let pitch = Int(pitchDeg.rounded())
        if pitch > 0 {
            return String(localized: "\(direction), \(pitch)° up", bundle: .module, comment: "360° viewer heading with the view tilted up")
        }
        if pitch < 0 {
            return String(localized: "\(direction), \(-pitch)° down", bundle: .module, comment: "360° viewer heading with the view tilted down")
        }
        return direction
    }

    static let noExits = String(localized: "No exits from this stop.", bundle: .module)
    static let noPoints = String(localized: "No points marked at this stop.", bundle: .module)
    static let exitsHeading = String(localized: "Exits", bundle: .module, comment: "Text tour: links from a stop")
    static let pointsHeading = String(localized: "Points at this stop", bundle: .module, comment: "Text tour: hotspots of a stop")
    static let toursHeading = String(localized: "Tours", bundle: .module, comment: "Section title listing a place's tours")
    static let noTours = String(localized: "No tours of this place yet.", bundle: .module)
    static let toursFailed = String(localized: "Couldn't load tours.", bundle: .module)
    static let exploreInside = String(localized: "Explore inside", bundle: .module, comment: "Primary action on a place page: open the tour")
    static let exploreInsideHeading = String(localized: "See inside", bundle: .module, comment: "Section title on the place page above the tour cards")
    static let recordedImagery = String(localized: "Recorded photos, not a live view.", bundle: .module)
    static let verificationHeading = String(localized: "Verification", bundle: .module)
    static let factsHeading = String(localized: "What was seen", bundle: .module)
    static let noFacts = String(localized: "No details recorded.", bundle: .module)

    static func stopAnnouncement(_ node: TourNode, locale: Locale) -> String {
        stopTitle(node, locale: locale)
    }

    static func errorMessage(_ error: DomainError) -> String {
        switch error {
        case .offline: String(localized: "You're offline. Check your connection and try again.", bundle: .module)
        case .unreachable: String(localized: "Can't reach the AccessLens service. Try again in a moment.", bundle: .module)
        case .notFound: String(localized: "This tour isn't available any more.", bundle: .module)
        case .rateLimited: String(localized: "Too many requests. Wait a moment and try again.", bundle: .module)
        default: String(localized: "Something went wrong on our side. Try again.", bundle: .module)
        }
    }
}
