import Domain
import Foundation
import Observation

/// Profiles on this phone plus the active one (08 §3 "multiple profiles … one is active").
/// The app target creates one instance and injects it with `.environment(model)`; other features read the active
/// profile through `ActiveProfileProvider`.
@MainActor
@Observable
public final class ProfilesModel: ActiveProfileProvider {
    public private(set) var profiles: [StoredProfile]
    public private(set) var activeProfileID: UUID?
    /// Set when the last write failed (e.g. the device is locked or out of space); the UI shows it inline.
    public private(set) var saveFailed = false

    @ObservationIgnored private let store: any ProfileStore
    @ObservationIgnored private let now: @Sendable () -> Date

    public init(store: any ProfileStore, now: @escaping @Sendable () -> Date = { .now }) {
        self.store = store
        self.now = now
        profiles = store.loadProfiles()
        activeProfileID = store.activeProfileID()
        // A stored profile list without an active id: make the first one active.
        if activeProfileID == nil, let first = profiles.first {
            activeProfileID = first.id
            try? store.setActiveProfileID(first.id)
        }
    }

    public var activeProfile: StoredProfile? {
        activeProfileID.flatMap { id in profiles.first { $0.id == id } }
    }

    public var hasProfiles: Bool { !profiles.isEmpty }

    public func profile(id: UUID) -> StoredProfile? { profiles.first { $0.id == id } }

    /// A new, unsaved profile prefilled from a template. Choosing a template opens the editor before saving (04 §5.1).
    public func draft(from template: ProfileTemplate, name: String) -> StoredProfile {
        StoredProfile(name: name, createdAt: now(), body: template.makeBody())
    }

    /// Saves (inserts or replaces) a profile. The first profile ever saved becomes active.
    @discardableResult
    public func save(_ profile: StoredProfile) -> Bool {
        var profile = profile
        profile.updatedAt = now()
        do {
            try store.save(profile)
            if let index = profiles.firstIndex(where: { $0.id == profile.id }) {
                profiles[index] = profile
            } else {
                profiles.append(profile)
            }
            if activeProfileID == nil { try store.setActiveProfileID(profile.id); activeProfileID = profile.id }
            saveFailed = false
            return true
        } catch {
            saveFailed = true
            return false
        }
    }

    /// Deletes a profile. If it was active, the first remaining profile becomes active (or none).
    @discardableResult
    public func delete(id: UUID) -> Bool {
        do {
            try store.delete(id: id)
            profiles.removeAll { $0.id == id }
            if activeProfileID == id || activeProfileID == nil {
                let next = profiles.first?.id
                try store.setActiveProfileID(next)
                activeProfileID = next
            }
            saveFailed = false
            return true
        } catch {
            saveFailed = true
            return false
        }
    }

    public func setActive(id: UUID) {
        guard profiles.contains(where: { $0.id == id }), id != activeProfileID else { return }
        do {
            try store.setActiveProfileID(id)
            activeProfileID = id
            saveFailed = false
        } catch {
            saveFailed = true
        }
    }
}
