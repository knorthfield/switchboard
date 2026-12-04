/// A room as the room list shows it.
struct RoomSummary: Identifiable, Equatable {
    let id: String
    var name: String
    var hasActiveCall: Bool
}
