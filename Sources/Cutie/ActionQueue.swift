import Boutique
import Foundation

/// Own one queue per store. The caller decides when to dispatch and how the transport deduplicates retries.
@MainActor
public final class ActionQueue<Payload: Codable & Sendable> {
	private let store: Store<PendingAction<Payload>>
	private var activeIDs = Set<UUID>()

	public init(store: Store<PendingAction<Payload>>) {
		self.store = store
	}

	public func pendingActions() async throws -> [PendingAction<Payload>] {
		try await self.store.itemsHaveLoaded()

		return self.store.items.sorted { first, second in
			(first.createdAt, first.id.uuidString) < (second.createdAt, second.id.uuidString)
		}
	}

	public func enqueue(_ action: PendingAction<Payload>) async throws {
		try self.begin(action.id)
		defer { self.activeIDs.remove(action.id) }

		try await self.store.itemsHaveLoaded()

		guard self.action(action.id) == nil else { throw QueueError.duplicate }
		guard action.state == .queued, action.attempts == 0 else { throw QueueError.invalidAction }

		try await self.store.insert(action)
	}

	/// The operation must return only once the caller has a durable acknowledgement.
	/// Reuse the action ID as the remote idempotency key, including after a restart.
	public func perform<Result>(_ id: UUID, operation: (PendingAction<Payload>) async throws -> Result) async throws -> Result {
		try await self.perform(id, checkpointing: { action, _ in try await operation(action) })
	}

	/// Persist an updated payload during an attempt before executing a step that cannot safely be repeated.
	public func perform<Result>(_ id: UUID, checkpointing operation: @MainActor (PendingAction<Payload>, @MainActor (Payload) async throws -> Void) async throws -> Result) async throws -> Result {
		try self.begin(id)
		defer { self.activeIDs.remove(id) }

		try await self.store.itemsHaveLoaded()

		guard var action = self.action(id) else { throw QueueError.missing }

		action.state = .inFlight
		action.attempts += 1

		try await self.store.insert(action)

		let result: Result

		do {
			try Task.checkCancellation()
			result = try await operation(action) { payload in
				var updated = action
				updated.payload = payload
				try await self.store.insert(updated)
				action = updated
			}
		} catch {
			action.state = .needsRetry

			// If the retry marker cannot be written, the durable in-flight entry remains recoverable.
			try? await self.store.insert(action)

			throw error
		}

		try await self.store.remove(action)

		return result
	}

	public func discard(_ id: UUID) async throws {
		try self.begin(id)
		defer { self.activeIDs.remove(id) }

		try await self.store.itemsHaveLoaded()

		guard let action = self.action(id) else { return }

		try await self.store.remove(action)
	}
}

private extension ActionQueue {
	func action(_ id: UUID) -> PendingAction<Payload>? {
		self.store.items.first(where: { $0.id == id })
	}

	func begin(_ id: UUID) throws {
		guard self.activeIDs.insert(id).inserted else { throw QueueError.busy }
	}
}
