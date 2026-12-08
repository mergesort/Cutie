import Boutique
import Cutie
import Foundation
import Testing

@MainActor
struct ActionJournalTests {
	@Test
	func opensAndUpdatesExistingEntityKeyedRowsWithoutReencoding() async throws {
		let directory = FileManager.Directory.temporary(appendingPath: UUID().uuidString)
		let engine = try #require(SQLiteStorageEngine(directory: directory, databaseFilename: "pending"))
		let oldStore = try await Store<LegacyEntry>(storage: engine)
		let entityID = UUID()
		let snapshot = LegacyEntry.update(id: entityID, value: "before edit")
		let migration = LegacyEntry.migrate(id: UUID(), value: "guest item")

		try await oldStore.insert([snapshot, migration])

		let reopenedEngine = try #require(SQLiteStorageEngine(directory: directory, databaseFilename: "pending"))
		let reopenedStore = try await Store<LegacyEntry>(storage: reopenedEngine)
		let journal = ActionJournal(store: reopenedStore)

		#expect(Set(journal.items) == Set([snapshot, migration]))

		let replacement = LegacyEntry.overwrite(id: migration.id, value: "guest item")
		try await journal.insert([replacement])
		try await journal.remove([migration])

		// Legacy removal is by entity key. Preserve it for the journal, not the retry queue.
		#expect(journal.items == [snapshot])

		let legacyEngine = try #require(SQLiteStorageEngine(directory: directory, databaseFilename: "pending"))
		let legacyReader = try await Store<LegacyEntry>(storage: legacyEngine)
		#expect(legacyReader.items == [snapshot])

		try await journal.removeAll()
		let resetEngine = try #require(SQLiteStorageEngine(directory: directory, databaseFilename: "pending"))
		let afterReset = try await Store<LegacyEntry>(storage: resetEngine)
		#expect(afterReset.items.isEmpty)
	}

	@Test(arguments: [false, true])
	func stagedGuestBatchSurvivesReopenAndRetainsOnlyFailedOverwrite(useJournal: Bool) async throws {
		let directory = FileManager.Directory.temporary(appendingPath: UUID().uuidString)
		let succeeded = LegacyEntry.migrate(id: UUID(), value: "succeeded")
		let duplicate = LegacyEntry.migrate(id: UUID(), value: "duplicate")
		let failed = LegacyEntry.migrate(id: UUID(), value: "failed")
		let staged = [succeeded, duplicate, failed]
		let overwrite = LegacyEntry.overwrite(id: failed.id, value: "failed")

		let initialEngine = try #require(SQLiteStorageEngine(directory: directory, databaseFilename: "pending"))
		let initialStore = try await Store<LegacyEntry>(storage: initialEngine)
		if useJournal {
			try await ActionJournal(store: initialStore).insert(staged)
		} else {
			try await initialStore.insert(staged)
		}

		let resumedEngine = try #require(SQLiteStorageEngine(directory: directory, databaseFilename: "pending"))
		let resumedStore = try await Store<LegacyEntry>(storage: resumedEngine)
		#expect(Set(resumedStore.items) == Set(staged))

		// Like guest migration, replace the failed row before looking up the remaining migrate rows.
		if useJournal {
			let journal = ActionJournal(store: resumedStore)
			try await journal.insert(overwrite)
			try await journal.remove(journal.items.filter(\.isMigration))
		} else {
			try await resumedStore.insert(overwrite)
			try await resumedStore.remove(resumedStore.items.filter(\.isMigration))
		}

		let finalEngine = try #require(SQLiteStorageEngine(directory: directory, databaseFilename: "pending"))
		let finalStore = try await Store<LegacyEntry>(storage: finalEngine)
		#expect(finalStore.items == [overwrite])
	}
}

// MARK: Test Fixtures

private enum LegacyEntry: Codable, Hashable, Identifiable {
	case update(id: UUID, value: String)
	case migrate(id: UUID, value: String)
	case overwrite(id: UUID, value: String)

	var isMigration: Bool {
		if case .migrate = self {
			true
		} else {
			false
		}
	}

	var id: UUID {
		switch self {
		case .update(let id, _), .migrate(let id, _), .overwrite(let id, _):
			id
		}
	}
}
