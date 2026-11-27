import Domain
import Foundation

/// Generated measurement / verification / connection types ↔ Domain models (07 §4.5, §4.7).
extension Mapping {
    // MARK: Measurements

    static func createMeasurementDTO(_ m: NewMeasurement) throws -> Components.Schemas.CreateMeasurementRequest {
        guard let quantity = Components.Schemas.MeasurementQuantity(rawValue: m.quantity.rawValue) else {
            throw InvalidRequestValue(field: "quantity", value: m.quantity.rawValue)
        }
        guard let unit = Components.Schemas.MeasurementUnit(rawValue: m.unit.rawValue) else {
            throw InvalidRequestValue(field: "unit", value: m.unit.rawValue)
        }
        guard let method = Components.Schemas.MeasurementMethod(rawValue: m.method.rawValue) else {
            throw InvalidRequestValue(field: "method", value: m.method.rawValue)
        }
        let note = m.note?.trimmingCharacters(in: .whitespacesAndNewlines)
        let device = m.deviceModel?.trimmingCharacters(in: .whitespacesAndNewlines)
        return Components.Schemas.CreateMeasurementRequest(
            quantity: quantity,
            value: m.value,
            unit: unit,
            method: method,
            uncertainty: m.uncertainty,
            measuredAt: m.measuredAt,
            deviceModel: device.flatMap { $0.isEmpty ? nil : String($0.prefix(64)) },
            note: note.flatMap { $0.isEmpty ? nil : String($0.prefix(500)) }
        )
    }

    static func measurement(_ dto: Components.Schemas.Measurement) -> RecordedMeasurement {
        RecordedMeasurement(
            id: uuid(dto.id),
            observationID: uuid(dto.observationId),
            quantity: .make(rawValue: dto.quantity.rawValue),
            value: dto.value,
            unit: .make(rawValue: dto.unit.rawValue),
            method: .make(rawValue: dto.method.rawValue),
            uncertainty: dto.uncertainty,
            measuredAt: dto.measuredAt,
            usedForResults: dto.usedForResults
        )
    }

    // MARK: Verifications

    static func createVerificationDTO(_ v: NewVerification) throws -> Components.Schemas.CreateVerificationRequest {
        guard let verdict = Components.Schemas.VerificationVerdict(rawValue: v.verdict.rawValue) else {
            throw InvalidRequestValue(field: "verdict", value: v.verdict.rawValue)
        }
        return Components.Schemas.CreateVerificationRequest(
            verdict: verdict,
            comment: v.comment,
            evidenceMediaId: v.evidenceMediaID.map(id)
        )
    }

    static func verification(_ dto: Components.Schemas.VerificationRecorded) -> VerificationReceipt {
        VerificationReceipt(
            id: uuid(dto.id),
            observationID: uuid(dto.observationId),
            verdict: .make(rawValue: dto.verdict.rawValue),
            createdAt: dto.createdAt,
            verificationLevel: .make(rawValue: dto.verificationLevel.rawValue)
        )
    }

    // MARK: Connections

    static func createConnectionDTO(_ c: NewConnection) throws -> Components.Schemas.CreateConnectionRequest {
        guard let mode = Components.Schemas.ConnectionMode(rawValue: c.mode.rawValue) else {
            throw InvalidRequestValue(field: "mode", value: c.mode.rawValue)
        }
        return Components.Schemas.CreateConnectionRequest(
            fromCheckpointId: id(c.fromCheckpointID),
            toCheckpointId: id(c.toCheckpointID),
            mode: mode,
            isBidirectional: c.isBidirectional,
            note: c.note
        )
    }

    static func connection(_ dto: Components.Schemas.CheckpointConnection) -> CheckpointConnection {
        CheckpointConnection(
            id: uuid(dto.id),
            placeID: uuid(dto.placeId),
            fromCheckpointID: uuid(dto.fromCheckpointId),
            toCheckpointID: uuid(dto.toCheckpointId),
            mode: .make(rawValue: dto.mode.rawValue),
            isBidirectional: dto.isBidirectional,
            note: dto.note
        )
    }
}
