import Foundation
import os

/// On-device storage of needs profiles and the active profile (ADR-014, 10 §4).
/// Implementations must never print or log profile contents.
public protocol ProfileStore: Sendable {
    /// All stored profiles, oldest first. A missing or unreadable file gives an empty list.
    func loadProfiles() -> [StoredProfile]
    /// Inserts the profile, or replaces the stored profile with the same id.
    func save(_ profile: StoredProfile) throws
    func delete(id: UUID) throws
    func activeProfileID() -> UUID?
    func setActiveProfileID(_ id: UUID?) throws
}

/// Shape of the single profiles file. Local only; never sent anywhere.
struct ProfileFile: Codable, Sendable {
    static let currentVersion = 1

    var version: Int
    var activeProfileID: UUID?
    var profiles: [StoredProfile]

    static let empty = ProfileFile(version: currentVersion, activeProfileID: nil, profiles: [])

    mutating func upsert(_ profile: StoredProfile) {
        if let index = profiles.firstIndex(where: { $0.id == profile.id }) {
            profiles[index] = profile
        } else {
            profiles.append(profile)
        }
    }

    mutating func remove(id: UUID) {
        profiles.removeAll { $0.id == id }
        if activeProfileID == id { activeProfileID = nil }
    }
}

/// Keeps every profile in ONE JSON file, by default `Application Support/Profiles/profiles.json`:
/// written atomically with complete file protection, and the file and its folder are excluded from
/// iCloud/device backups (App Store 5.1.3(ii); ADR-014). Atomic writes replace the file, so the backup
/// exclusion is re-applied after every write.
public final class FileProfileStore: ProfileStore {
    public let fileURL: URL
    private let lock = OSAllocatedUnfairLock()

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// `Application Support/Profiles/profiles.json`.
    public static func defaultFileURL() throws -> URL {
        let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return support.appending(path: "Profiles", directoryHint: .isDirectory).appending(path: "profiles.json", directoryHint: .notDirectory)
    }

    public func loadProfiles() -> [StoredProfile] {
        lock.withLock { readFile().profiles }
    }

    public func save(_ profile: StoredProfile) throws {
        try lock.withLock {
            var file = readFile()
            file.upsert(profile)
            try writeFile(file)
        }
    }

    public func delete(id: UUID) throws {
        try lock.withLock {
            var file = readFile()
            file.remove(id: id)
            try writeFile(file)
        }
    }

    public func activeProfileID() -> UUID? {
        lock.withLock {
            let file = readFile()
            // An id that no longer matches a profile is not active.
            return file.activeProfileID.flatMap { id in file.profiles.contains { $0.id == id } ? id : nil }
        }
    }

    public func setActiveProfileID(_ id: UUID?) throws {
        try lock.withLock {
            var file = readFile()
            file.activeProfileID = id
            try writeFile(file)
        }
    }

    // MARK: - File access (call with the lock held)

    /// Missing file → empty. Corrupt or unreadable file → empty, without crashing; the next save replaces it.
    private func readFile() -> ProfileFile {
        guard let data = try? Data(contentsOf: fileURL) else { return .empty }
        guard let file = try? Self.decoder.decode(ProfileFile.self, from: data) else {
            // Do not log the contents: they are likely health data.
            Logger(subsystem: "org.iaustartupsociety.accesslens", category: "profiles")
                .error("Profiles file unreadable; starting with no profiles")
            return .empty
        }
        return file
    }

    private func writeFile(_ file: ProfileFile) throws {
        let fm = FileManager.default
        var directory = fileURL.deletingLastPathComponent()
        if !fm.fileExists(atPath: directory.path(percentEncoded: false)) {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        }
        try Self.excludeFromBackup(&directory)
        let data = try Self.encoder.encode(file)
        try data.write(to: fileURL, options: [.atomic, .completeFileProtection])
        var url = fileURL
        try Self.excludeFromBackup(&url)
    }

    private static func excludeFromBackup(_ url: inout URL) throws {
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}

/// Store for previews, UI tests and unit tests. Nothing touches the disk.
public final class InMemoryProfileStore: ProfileStore {
    private let state: OSAllocatedUnfairLock<ProfileFile>

    public init(profiles: [StoredProfile] = [], activeProfileID: UUID? = nil) {
        state = OSAllocatedUnfairLock(initialState: ProfileFile(version: ProfileFile.currentVersion, activeProfileID: activeProfileID, profiles: profiles))
    }

    public func loadProfiles() -> [StoredProfile] { state.withLock { $0.profiles } }

    public func save(_ profile: StoredProfile) throws { state.withLock { $0.upsert(profile) } }

    public func delete(id: UUID) throws { state.withLock { $0.remove(id: id) } }

    public func activeProfileID() -> UUID? {
        state.withLock { file in file.activeProfileID.flatMap { id in file.profiles.contains { $0.id == id } ? id : nil } }
    }

    public func setActiveProfileID(_ id: UUID?) throws { state.withLock { $0.activeProfileID = id } }
}
