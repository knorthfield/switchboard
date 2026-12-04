import MatrixRustSDK

/// Changes an SDK listener callback into a closure, so that a service can feed an `AsyncStream`.
/// Add an extension for each SDK listener protocol that the app uses.
final class SDKListener<Value: Sendable>: Sendable {
    private let onValue: @Sendable (Value) -> Void

    init(_ onValue: @escaping @Sendable (Value) -> Void) {
        self.onValue = onValue
    }

    /// Makes a stream and the listener that feeds it.
    static func stream() -> (stream: AsyncStream<Value>, listener: SDKListener) {
        let (stream, continuation) = AsyncStream.makeStream(of: Value.self)
        return (stream, SDKListener { continuation.yield($0) })
    }
}

extension SDKListener: RoomListEntriesListener where Value == [RoomListEntriesUpdate] {
    func onUpdate(roomEntriesUpdate: [RoomListEntriesUpdate]) {
        onValue(roomEntriesUpdate)
    }
}
