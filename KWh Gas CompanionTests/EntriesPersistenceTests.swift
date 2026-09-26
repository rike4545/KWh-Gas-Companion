import Foundation
import Testing
@testable import KWh_Gas_Companion

@MainActor
struct EntriesPersistenceTests {
    private func fixture() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("entries.json")
    }

    private func seed(_ entries: [ExpenseEntry], at url: URL) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(entries).write(to: url)
    }

    @Test func startupEditWinsAndSurvivesReload() async throws {
        let url = try fixture()
        let original = ExpenseEntry(date: Date(timeIntervalSince1970: 1000), amount: 10)
        try seed([original], at: url)
        let store = EntriesStore(saveURL: url)
        var edited = original
        edited.amount = 25
        store.upsert(edited)
        await store.waitUntilLoaded()
        #expect(store.entries.count == 1)
        #expect(store.entries.first?.amount == 25)
        try await store.saveNow()
        let reloaded = EntriesStore(saveURL: url)
        await reloaded.waitUntilLoaded()
        #expect(reloaded.entries.first?.amount == 25)
    }

    @Test func startupDeleteAndClearDoNotResurrectData() async throws {
        let url = try fixture()
        let entry = ExpenseEntry(date: .now, amount: 12)
        try seed([entry], at: url)
        let store = EntriesStore(saveURL: url)
        store.remove(id: entry.id)
        await store.waitUntilLoaded()
        #expect(store.entries.isEmpty)
        let clearURL = try fixture()
        try seed([entry], at: clearURL)
        let cleared = EntriesStore(saveURL: clearURL)
        cleared.clearAll()
        await cleared.waitUntilLoaded()
        #expect(cleared.entries.isEmpty)
        try await cleared.saveNow()
    }

    @Test func batchUpsertAndAddKeepUniqueIDs() async throws {
        let store = EntriesStore(saveURL: try fixture())
        await store.waitUntilLoaded()
        let entry = ExpenseEntry(date: .now, amount: 12)
        var edited = entry
        edited.amount = 30
        store.upsertMany([entry, edited])
        store.add(edited)
        #expect(store.entries.count == 1)
        #expect(store.entries.first?.amount == 30)
        try await store.saveNow()
    }

    @Test func unreadableFileIsPreserved() async throws {
        let url = try fixture()
        let data = Data("broken JSON".utf8)
        try data.write(to: url)
        let store = EntriesStore(saveURL: url)
        await store.waitUntilLoaded()
        #expect(store.persistenceError != nil)
        let siblings = try FileManager.default.contentsOfDirectory(at: url.deletingLastPathComponent(), includingPropertiesForKeys: nil)
        let backup = try #require(siblings.first { $0.lastPathComponent.contains("unreadable-") })
        #expect(try Data(contentsOf: backup) == data)
    }

    @Test func saveFailureIsReported() async throws {
        let url = try fixture().appendingPathComponent("missing/entries.json")
        let store = EntriesStore(saveURL: url)
        await store.waitUntilLoaded()
        do {
            try await store.saveNow()
            Issue.record("Expected writing to missing parent to fail")
        } catch { }
    }
}
