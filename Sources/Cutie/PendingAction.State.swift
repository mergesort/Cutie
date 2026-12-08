public extension PendingAction {
	enum State: String, Codable, Sendable {
		case queued
		case inFlight
		case needsRetry
	}
}
