import Boutique

/// Stores caller-managed actions without changing the entry's encoding or storage key.
/// Use ActionQueue when Cutie should manage attempts and acknowledgments instead.
@MainActor
public struct ActionJournal<Entry: StorableItem> {
	private let store: Store<Entry>

	public var items: [Entry] {
		self.store.items
	}

	public init(store: Store<Entry>) {
		self.store = store
	}

	public func itemsHaveLoaded() async throws {
		try await self.store.itemsHaveLoaded()
	}

	public func insert(_ entry: Entry) async throws {
		try await self.store.insert(entry)
	}

	public func insert(_ entries: [Entry]) async throws {
		try await self.store.insert(entries)
	}

	public func remove(_ entry: Entry) async throws {
		try await self.store.remove(entry)
	}

	public func remove(_ entries: [Entry]) async throws {
		try await self.store.remove(entries)
	}

	public func removeAll() async throws {
		try await self.store.removeAll()
	}
}
