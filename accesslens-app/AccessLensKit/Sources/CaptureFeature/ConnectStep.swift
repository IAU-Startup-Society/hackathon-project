import DesignSystem
import Domain
import SwiftUI

// "From here you can reach…" (P04-T11, 04 §5.7 step 5). A connection only records that two checkpoints are linked
// and how; it never says the way is usable (06 §4.3, 09 §6.4).

extension CaptureFlowModel {
    /// Other checkpoints of the chosen place.
    public var connectTargets: [Checkpoint] {
        guard let place, let checkpoint else { return [] }
        return place.checkpoints.filter { $0.id != checkpoint.id }
    }

    /// The step is offered to contributors when the place has another checkpoint to link to.
    public var offersConnect: Bool { connectionsService != nil && isContributor && !connectTargets.isEmpty }

    var stepAfterEntrance: Step { offersConnect ? .connect : .publish }

    /// Connections already recorded from or to the chosen checkpoint (existing + added now).
    public var connectionsHere: [CheckpointConnection] {
        guard let here = checkpoint?.id else { return [] }
        var seen = Set<UUID>()
        return (existingConnections + addedConnections).filter { $0.otherEnd(from: here) != nil && seen.insert($0.id).inserted }
    }

    public func loadConnections() async {
        guard let connectionsService, let place else { return }
        existingConnections = (try? await connectionsService.connections(placeID: place.id)) ?? existingConnections
    }

    /// Records a link from the chosen checkpoint to `other`.
    @discardableResult
    public func addConnection(to other: Checkpoint, mode: ConnectionMode, direction: ConnectionDirection) async -> Bool {
        guard let connectionsService, let place, let here = checkpoint else { return false }
        savingConnection = true
        defer { savingConnection = false }
        do {
            let created = try await connectionsService.createConnection(
                placeID: place.id, NewConnection(here: here.id, other: other.id, mode: mode, direction: direction)
            )
            addedConnections.append(created)
            connectError = nil
            return true
        } catch DomainError.server(let code, _, _) where code == "conflict" {
            connectError = C("This link is already recorded.")
        } catch let error as DomainError where error.isForbidden {
            connectError = C("Only contributors can add links between checkpoints.")
        } catch DomainError.notFound {
            connectError = C("That checkpoint isn't available any more.")
        } catch {
            connectError = CaptureText.message(error)
        }
        return false
    }

    /// Done or Skip: on to the publish preview.
    public func finishConnect() {
        connectError = nil
        path.append(.publish)
    }

    func checkpointName(_ id: UUID) -> String {
        place?.checkpoints.first { $0.id == id }?.name ?? C("Another checkpoint")
    }
}

enum ConnectText {
    static let modes: [ConnectionMode] = [.walkway, .door, .ramp, .stairs, .elevator, .platformLift, .escalator, .notSure]

    static func mode(_ m: ConnectionMode) -> String {
        switch m {
        case .walkway: C("Walkway or corridor")
        case .door: C("Door")
        case .ramp: C("Ramp")
        case .stairs: C("Stairs")
        case .elevator: C("Elevator")
        case .platformLift: C("Platform lift")
        case .escalator: C("Escalator")
        case .notSure, .unknown: C("Not sure")
        }
    }

    static func direction(_ d: ConnectionDirection) -> String {
        switch d {
        case .bothWays: C("Both ways")
        case .fromHereOnly: C("Only from here to there")
        case .toHereOnly: C("Only from there to here")
        }
    }

    /// "Lobby · Door · both ways".
    static func summary(_ c: CheckpointConnection, here: UUID, name: (UUID) -> String) -> String {
        let other = c.otherEnd(from: here) ?? c.toCheckpointID
        let way: String = c.isBidirectional
            ? C("both ways")
            : (c.fromCheckpointID == here ? C("only from here") : C("only towards here"))
        return name(other) + " · " + mode(c.mode) + " · " + way
    }
}

struct ConnectStepView: View {
    @Bindable var model: CaptureFlowModel
    @State private var target: UUID?
    @State private var mode: ConnectionMode = .walkway
    @State private var direction: ConnectionDirection = .bothWays

    var body: some View {
        Form {
            Section {
                Text(C("From here you can reach…"))
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(C("Optional. Record which other checkpoint you can get to from \(model.checkpoint?.name ?? ""), and how. This only records that the two spots are linked and how — it doesn't say whether the way is usable."))
                    .font(.footnote)
                    .foregroundStyle(Color.al.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !model.connectionsHere.isEmpty, let here = model.checkpoint?.id {
                Section(C("Already linked")) {
                    ForEach(model.connectionsHere) { c in
                        Label(ConnectText.summary(c, here: here, name: model.checkpointName), systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                    }
                }
            }
            Section(C("Add a link")) {
                Picker(C("To"), selection: $target) {
                    Text(C("Choose a checkpoint")).tag(UUID?.none)
                    ForEach(model.connectTargets) { Text($0.name).tag(UUID?.some($0.id)) }
                }
                .accessibilityIdentifier("capture.connectTarget")
                Picker(C("How"), selection: $mode) {
                    ForEach(ConnectText.modes, id: \.self) { Text(ConnectText.mode($0)).tag($0) }
                }
                Picker(C("Direction"), selection: $direction) {
                    ForEach(ConnectionDirection.allCases, id: \.self) { Text(ConnectText.direction($0)).tag($0) }
                }
                Button {
                    guard let target, let other = model.connectTargets.first(where: { $0.id == target }) else { return }
                    Task {
                        if await model.addConnection(to: other, mode: mode, direction: direction) {
                            self.target = nil
                            AccessibilityNotification.Announcement(C("Link added")).post()
                        }
                    }
                } label: {
                    HStack {
                        if model.savingConnection { ProgressView() }
                        Text(C("Add link"))
                    }
                    .frame(maxWidth: .infinity, minHeight: HitArea.minimum)
                }
                .disabled(target == nil || model.savingConnection)
                .accessibilityIdentifier("capture.addConnection")
            }
            if let error = model.connectError {
                Section { Label(error, systemImage: "exclamationmark.circle").foregroundStyle(ColorToken.statusBarrier.color) }
            }
            Section {
                Button {
                    model.finishConnect()
                } label: {
                    Text(model.addedConnections.isEmpty ? C("Skip") : C("Continue"))
                        .frame(maxWidth: .infinity, minHeight: HitArea.minimum)
                }
                .buttonStyle(.alPrimary)
                .accessibilityIdentifier("capture.connectContinue")
            }
            .listRowBackground(Color.clear)
        }
        .navigationTitle(C("Links"))
        .navigationBarTitleDisplayMode(.inline)
        .scrollContentBackground(.hidden)
        .background(Color.al.canvas)
        .task { await model.loadConnections() }
    }
}
