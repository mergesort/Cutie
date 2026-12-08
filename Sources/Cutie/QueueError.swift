public enum QueueError: Error, Equatable, Sendable {
	case busy
	case duplicate
	case invalidAction
	case missing
}
