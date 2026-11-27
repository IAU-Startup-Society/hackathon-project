import Foundation
import Testing
@testable import Domain

@Suite("File profile store")
struct FileProfileStoreTests {
    let directory: URL
    let fileURL: URL

    init() throws {
        directory = FileManager.default.temporaryDirectory
            .appending(path: "ProfileStoreTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        fileURL = directory.appending(path: "Profiles", directoryHint: .isDirectory).appending(path: "profiles.json")
    }

    private func cleanUp() { try? FileManager.default.removeItem(at: directory) }

    private func profile(_ name: String, _ key: ProfileTemplateKey = .manualWheelchair) -> StoredProfile {
        // Whole seconds: the file stores ISO 8601 dates without fractions.
        StoredProfile(name: name, createdAt: Date(timeIntervalSince1970: 1_800_000_000), body: ProfileTemplate.template(key).makeBody())
    }

    /// Fresh URL each time: `URL` caches resource values.
    private func isExcludedFromBackup(_ url: URL) throws -> Bool {
        let fresh = URL(fileURLWithPath: url.path(percentEncoded: false))
        return try #require(fresh.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup)
    }

    @Test("Missing file → no profiles and no active profile")
    func emptyStart() {
        defer { cleanUp() }
        let store = FileProfileStore(fileURL: fileURL)
        #expect(store.loadProfiles().isEmpty)
        #expect(store.activeProfileID() == nil)
    }

    @Test("Save, replace, delete and active id persist across store instances")
    func persistence() throws {
        defer { cleanUp() }
        let me = profile("Me")
        var dad = profile("With Dad", .walkerRollator)
        let store = FileProfileStore(fileURL: fileURL)
        try store.save(me)
        try store.save(dad)
        try store.setActiveProfileID(dad.id)

        dad.name = "Dad"
        try store.save(dad)
        let reopened = FileProfileStore(fileURL: fileURL)
        #expect(reopened.loadProfiles() == [me, dad])
        #expect(reopened.activeProfileID() == dad.id)

        try reopened.delete(id: dad.id)
        #expect(FileProfileStore(fileURL: fileURL).loadProfiles() == [me])
        #expect(FileProfileStore(fileURL: fileURL).activeProfileID() == nil)
    }

    @Test("File and folder are excluded from backup after the first and after a second save")
    func excludedFromBackup() throws {
        defer { cleanUp() }
        let store = FileProfileStore(fileURL: fileURL)
        try store.save(profile("Me"))
        #expect(try isExcludedFromBackup(fileURL))
        #expect(try isExcludedFromBackup(fileURL.deletingLastPathComponent()))

        // Atomic writes replace the file; the flag must be re-applied.
        try store.save(profile("With Dad"))
        #expect(try isExcludedFromBackup(fileURL))
        try store.setActiveProfileID(nil)
        #expect(try isExcludedFromBackup(fileURL))
    }

    @Test("File is written with complete protection (where the platform reports it)")
    func fileProtection() throws {
        defer { cleanUp() }
        let store = FileProfileStore(fileURL: fileURL)
        try store.save(profile("Me"))
        let attributes = try FileManager.default.attributesOfItem(atPath: fileURL.path(percentEncoded: false))
        // The iOS Simulator runs on the Mac file system and may not report data protection classes; a device does.
        if let protection = attributes[.protectionKey] as? FileProtectionType {
            #expect(protection == .complete)
        }
    }

    @Test("A corrupt file starts empty without crashing, and the next save replaces it")
    func corruptFile() throws {
        defer { cleanUp() }
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("{ not json".utf8).write(to: fileURL)
        let store = FileProfileStore(fileURL: fileURL)
        #expect(store.loadProfiles().isEmpty)
        #expect(store.activeProfileID() == nil)

        let me = profile("Me")
        try store.save(me)
        #expect(FileProfileStore(fileURL: fileURL).loadProfiles() == [me])
    }

    @Test("A file of the wrong shape also starts empty")
    func wrongShape() throws {
        defer { cleanUp() }
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"version":1,"profiles":[{"id":"nope"}]}"#.utf8).write(to: fileURL)
        #expect(FileProfileStore(fileURL: fileURL).loadProfiles().isEmpty)
    }

    @Test("Default location is Application Support/Profiles/profiles.json")
    func defaultLocation() throws {
        let url = try FileProfileStore.defaultFileURL()
        #expect(url.lastPathComponent == "profiles.json")
        #expect(url.deletingLastPathComponent().lastPathComponent == "Profiles")
        #expect(url.path(percentEncoded: false).contains("Application Support"))
    }
}

@Suite("In-memory profile store")
struct InMemoryProfileStoreTests {
    @Test("Behaves like the file store")
    func basics() throws {
        let store = InMemoryProfileStore()
        let me = StoredProfile(name: "Me", body: ProfileTemplate.template(.cane).makeBody())
        try store.save(me)
        try store.setActiveProfileID(me.id)
        #expect(store.loadProfiles() == [me])
        #expect(store.activeProfileID() == me.id)
        try store.delete(id: me.id)
        #expect(store.loadProfiles().isEmpty)
        #expect(store.activeProfileID() == nil)
    }
}
