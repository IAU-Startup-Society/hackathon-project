import Domain
import Foundation
@testable import LensFeature
import simd
@testable import SpatialKit
import Testing

// AccessLens 3.0 path-first HUD wording and positive-feature rules (docs/path-first/03 §2, 08 §1).

private let wheelchair = MobilityNeeds(profile: ProfileTemplate.template(.manualWheelchair).makeBody(), name: "Wheelchair")

private func passage(end: PassageEnd, at: Double = 3.2, bend: CandidatePassage.Bend = .none) -> CandidatePassage {
    CandidatePassage(
        points: [SIMD3(0, 0, -1), SIMD3(0, 0, -Float(at))], halfWidths: [0.45, 0.45], startForwardM: 1, endForwardM: at,
        end: end, endPoint: SIMD3(0, 0, -Float(at) - 0.2), narrowestEstimateM: 1.1, bend: bend, support: .classifiedFloorPlane
    )
}

private func frame(_ t: simd_float4x4 = matrix_identity_float4x4) -> LiveFrameContext {
    LiveFrameContext(
        sessionID: UUID(), timestamp: 1, orientation: .right, sensorSize: PixelSize(width: 1920, height: 1440),
        intrinsics: CameraIntrinsics(fx: 1400, fy: 1400, cx: 960, cy: 720), cameraTransform: t, trackingState: .normal, hasSceneDepth: false
    )
}

private func cloud(_ category: String, impact: String = "positive_access_feature", box: UprightRect?, pose: simd_float4x4 = matrix_identity_float4x4) -> CloudOnlyObservation {
    CloudOnlyObservation(
        id: UUID(), observation: CloudObservationCode(trackRef: nil, category: category, kind: "structural", box: box?.array, pathRelation: "unclear", impact: impact),
        box: box, frame: frame(pose), receivedAt: 1
    )
}

@Suite("Path first — passage card")
struct PassageSummaryTests {
    @Test func candidateIsACandidateNeverAnInstruction() {
        let s = PassageSummary.make(.candidate(passage(end: .notObservedFurther)), status: .liveLocalOnly, needs: wheelchair)
        #expect(s.tone == .candidate)
        #expect(s.title == L("Possible passage ahead"))
        #expect(s.detail.contains("3.2"))
    }

    @Test func bendIsNamed() {
        let s = PassageSummary.make(.candidate(passage(end: .obstacle, bend: .left)), status: .live, needs: wheelchair)
        #expect(s.title == L("Possible passage ahead, bending left"))
    }

    @Test func stairsAreNotStepFreeForAWheelchairProfile() {
        let s = PassageSummary.make(.blocked(.levelChange, atForwardM: 1.4, nil), status: .live, needs: wheelchair)
        #expect(s.tone == .blocked)
        #expect(s.title == L("Stairs ahead — not step-free"))
        let cane = MobilityNeeds(profile: ProfileTemplate.template(.cane).makeBody(), name: "Cane")
        #expect(PassageSummary.make(.blocked(.levelChange, atForwardM: 1.4, nil), status: .live, needs: cane).title == L("Level change ahead"))
    }

    @Test func imageOnlyNeverGivesDistances() {
        let ip = ImagePassage(left: [UprightPoint(0.2, 1), UprightPoint(0.3, 0.5)], right: [UprightPoint(0.8, 1), UprightPoint(0.7, 0.5)], end: .obstacle, topY: 0.5, endSpan: 0.3...0.7)
        let s = PassageSummary.make(.imageOnly(.passage(ip)), status: .live, needs: wheelchair)
        #expect(s.tone == .limited)
        #expect(!s.detail.contains(" m"))
    }

    @Test func limitedTrackingHidesThePassageState() {
        let s = PassageSummary.make(.candidate(passage(end: .notObservedFurther)), status: .trackingLimited, needs: wheelchair)
        #expect(s.tone == .limited)
        #expect(s.title == L("Tracking limited"))
    }
}

@Suite("Path first — positive features")
struct PositiveFeatureTests {
    @Test func rampOnTheLeftKeepsItsSideWhileTheCameraHasNotTurned() {
        let f = PositiveFeature.from([cloud("ramp", box: UprightRect(x0: 0.05, y0: 0.5, x1: 0.3, y1: 0.9))], hints: [], currentPose: matrix_identity_float4x4)
        #expect(f == [PositiveFeature(category: "ramp", side: "left")])
        #expect(f[0].text.contains(L("slope and width not verified")))
    }

    @Test func noDirectionOnceTheCameraTurned() {
        let turned = simd_float4x4(simd_quatf(angle: 0.5, axis: SIMD3(0, 1, 0)))
        let f = PositiveFeature.from([cloud("ramp", box: UprightRect(x0: 0.05, y0: 0.5, x1: 0.3, y1: 0.9))], hints: [], currentPose: turned)
        #expect(f == [PositiveFeature(category: "ramp", side: nil)])
    }

    @Test func doorsAndOrdinaryObjectsAreNotListedAsHelpfulFeatures() {
        let f = PositiveFeature.from([cloud("door", box: nil), cloud("chair", impact: "may_block_passage", box: nil)], hints: [], currentPose: nil)
        #expect(f.isEmpty)
    }

    @Test func rampsComeFirst() {
        let f = PositiveFeature.from([cloud("handrail", box: nil), cloud("ramp", box: nil)], hints: [], currentPose: nil)
        #expect(f.map(\.category) == ["ramp", "handrail"])
    }
}
