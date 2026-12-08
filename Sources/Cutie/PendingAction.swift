import Boutique
import Foundation

public struct PendingAction<Payload: Codable & Sendable>: Codable, Identifiable, Sendable {
	public let id: UUID
	public internal(set) var payload: Payload
	public let createdAt: Date
	public internal(set) var state: State
	public internal(set) var attempts: Int

	public init(id: UUID = UUID(), payload: Payload, createdAt: Date = .now) {
		self.id = id
		self.payload = payload
		self.createdAt = createdAt
		self.state = .queued
		self.attempts = 0
	}
}
