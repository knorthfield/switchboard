/// A remote person in the current call.
struct CallParticipant: Identifiable, Equatable {
    /// The LiveKit identity: `@user:server:DEVICE`.
    let id: String
    var isSpeaking: Bool
    var audioLevel: Float
}
