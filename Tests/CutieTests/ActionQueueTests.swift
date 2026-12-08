import Boutique
import Cutie
import Foundation
import Testing

@MainActor
struct ActionQueueTests {
	@Test
	func queuePersistsEnqueueAndOrdersByCreation() async throws {
		let database = QueueDatabase()
		let original = database.queue()
		let later = PendingAction(payload: "later", createdAt: Date(timeIntervalSince1970: 20))
		let earlier = PendingAction(payload: "earlier", createdAt: Date(timeIntervalSince1970: 10))

		try await original.enqueue(later)
		try await original.enqueue(earlier)

		let reopened = try await database.queue().pendingActions()

		#expect(reopened.map(\.id) == [earlier.id, later.id])
		#expect(reopened.map(\.state) == [.queued, .queued])
	}

	@Test
	func retriesKeepTheSameIdentityAndSuccessRemovesTheRecord() async throws {
		let database = QueueDatabase()
		let queue = database.queue()
		let action = PendingAction(payload: "Send later")

		try await queue.enqueue(action)

		await #expect(throws: TestFailure.self) {
			try await queue.perform(action.id) { pending in
				#expect(pending.state == .inFlight)
				#expect(pending.attempts == 1)
				throw TestFailure.interrupted
			}
		}

		let restarted = database.queue()
		let retained = try #require(try await restarted.pendingActions().first)

		#expect(retained.state == .needsRetry)
		#expect(retained.id == action.id)

		let reply = try await restarted.perform(action.id) { pending in
			#expect(pending.id == retained.id)
			#expect(pending.attempts == 2)
			#expect(pending.payload == "Send later")

			return "accepted"
		}

		#expect(reply == "accepted")
		#expect(try await database.queue().pendingActions().isEmpty)
	}

	@Test
	func persistsAnInFlightActionBeforeCallingTheOperation() async throws {
		let database = QueueDatabase()
		let queue = database.queue()
		let action = PendingAction(payload: "One")

		try await queue.enqueue(action)
		try await queue.perform(action.id) { _ in
			let stored = try #require(try await database.queue().pendingActions().first)

			#expect(stored.state == .inFlight)
			#expect(stored.attempts == 1)

			await #expect(throws: QueueError.busy) {
				try await queue.discard(action.id)
			}
		}
	}

	@Test
	func duplicateEnqueueCannotReplaceAnExistingAction() async throws {
		let queue = QueueDatabase().queue()
		let action = PendingAction(payload: "original")

		try await queue.enqueue(action)

		await #expect(throws: QueueError.duplicate) {
			try await queue.enqueue(PendingAction(id: action.id, payload: "replacement"))
		}

		#expect(try await queue.pendingActions().map(\.payload) == ["original"])

		try await queue.discard(action.id)

		#expect(try await queue.pendingActions().isEmpty)
	}

	@Test
	func acknowledgingAnOlderOperationKeepsTheNewerOperation() async throws {
		let database = QueueDatabase()
		let queue = database.queue()
		let first = PendingAction(payload: "same entity")
		let second = PendingAction(payload: "same entity")

		try await queue.enqueue(first)
		try await queue.perform(first.id) { _ in
			try await queue.enqueue(second)
		}

		#expect(try await database.queue().pendingActions().map(\.id) == [second.id])
	}

	private enum TestFailure: Error {
		case interrupted
	}
}

private struct QueueDatabase {
	let folder = UUID().uuidString

	@MainActor
	func queue() -> ActionQueue<String> {
		let engine = SQLiteStorageEngine(directory: .temporary(appendingPath: self.folder))!

		return ActionQueue(store: Store(storage: engine))
	}
}
