import Domain
import Foundation
import Testing
@testable import LensFeature

/// P04-T10: Add measurement in the finding detail.
@MainActor
struct MeasurementTests {
    let store = InMemoryConsentStore(allowedProviderId: "fixture", safetyCardSeen: true)

    func makeModel(facts: FakeObservationFactsService?) -> LensModel {
        LensModel(lens: FakeLensService(), facts: facts, camera: FakeCamera(anchoring: false), consentStore: store, appVersion: "0.2.0")
    }

    @Test func numbersFollowTheLocaleAndAcceptEitherSeparator() {
        let tr = Locale(identifier: "tr_TR"), en = Locale(identifier: "en_US")
        #expect(MeasurementNumber.parse("8,5", locale: tr) == 8.5)
        #expect(MeasurementNumber.parse("8.5", locale: tr) == 8.5)
        #expect(MeasurementNumber.parse("8,5", locale: en) == 8.5)
        #expect(MeasurementNumber.parse(" 90 ", locale: en) == 90)
        #expect(MeasurementNumber.parse("1.234,5", locale: tr) == 1234.5)
        #expect(MeasurementNumber.parse("1,234.5", locale: en) == 1234.5)
        #expect(MeasurementNumber.parse("", locale: en) == nil)
        #expect(MeasurementNumber.parse("-3", locale: en) == nil)
        #expect(MeasurementNumber.parse("8,5,1", locale: tr) == nil)
        #expect(MeasurementNumber.parse("abc", locale: tr) == nil)
        #expect(MeasurementText.value(8.5, .cm, locale: tr) == "8,5 " + MeasurementText.unit(.cm))
    }

    @Test func onlyQuantitiesAndUnitsValidForTheFeatureAreOffered() {
        #expect(MeasurementQuantity.applicable(to: .door) == [.clearWidth, .thresholdHeight])
        #expect(MeasurementQuantity.applicable(to: .ramp) == [.slope, .rampLength])
        #expect(MeasurementQuantity.applicable(to: .stairs) == [.stepHeight, .stepCount])
        #expect(MeasurementQuantity.applicable(to: .handrail).isEmpty)
        #expect(MeasurementQuantity.slope.units == [.percent, .degrees])
        #expect(MeasurementQuantity.stepCount.units == [.count])
        #expect(!NewMeasurement(quantity: .slope, value: 8, unit: .cm, method: .digitalLevel).isValid(for: .ramp))
        #expect(!NewMeasurement(quantity: .stepCount, value: 3.5, unit: .count, method: .tapeMeasure).isValid(for: .stairs))
        #expect(NewMeasurement(quantity: .stepCount, value: 4, unit: .count, method: .tapeMeasure).isValid(for: .stairs))
        #expect(MeasurementMethod.manualEntry.contains(.visualEstimate))
        #expect(!MeasurementMethod.visualEstimate.isUsedForResults && MeasurementMethod.tapeMeasure.isUsedForResults)
    }

    @Test func addsAMeasurementToTheFindingsObservation() async throws {
        let facts = FakeObservationFactsService()
        let model = makeModel(facts: facts)
        await model.appear()
        let door = try #require(await model.addManual(type: .door, attributes: .none))
        #expect(model.measurableQuantities(door.id) == [.clearWidth, .thresholdHeight])
        let ok = await model.addMeasurement(door.id, NewMeasurement(quantity: .clearWidth, value: 90, unit: .cm, method: .visualEstimate, uncertainty: 2))
        #expect(ok)
        let recorded = try #require(model.measurements[door.id]?.first)
        #expect(recorded.observationID == door.id)
        #expect(recorded.value == 90 && recorded.unit == .cm && recorded.uncertainty == 2)
        #expect(!recorded.usedForResults)
        #expect(await facts.measurements.count == 1)
    }

    @Test func invalidOrRefusedMeasurementsShowAPlainError() async throws {
        let facts = FakeObservationFactsService()
        let model = makeModel(facts: facts)
        await model.appear()
        let door = try #require(await model.addManual(type: .door, attributes: .none))
        // Slope is not measured on a door: refused before sending.
        #expect(!(await model.addMeasurement(door.id, NewMeasurement(quantity: .slope, value: 5, unit: .percent, method: .digitalLevel))))
        #expect(model.measurementError != nil)
        #expect(await facts.measurements.isEmpty)
        await facts.setFailure(.server(code: "forbidden", retryable: false, requestId: nil))
        #expect(!(await model.addMeasurement(door.id, NewMeasurement(quantity: .clearWidth, value: 90, unit: .cm, method: .tapeMeasure))))
        #expect(model.measurementError == MeasurementTestsText.forbidden)
    }

    @Test func noServiceMeansNoMeasurementSection() async throws {
        let model = makeModel(facts: nil)
        await model.appear()
        let door = try #require(await model.addManual(type: .door, attributes: .none))
        #expect(model.measurableQuantities(door.id).isEmpty)
    }
}

enum MeasurementTestsText {
    @MainActor static var forbidden: String {
        LensModel.measurementMessage(DomainError.server(code: "forbidden", retryable: false, requestId: nil))
    }
}
