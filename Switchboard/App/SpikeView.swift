import SwiftUI

/// The phase 0 proof: sign in, list rooms, send a message, join a call. Phase 1 replaces it.
struct SpikeView: View {
    @Environment(MatrixService.self) private var matrix
    @Environment(CallService.self) private var call
    @State private var homeserver = "http://localhost:8008"
    @State private var username = ""
    @State private var password = ""
    @State private var selectedRoomID: String?
    @State private var message = ""
    @State private var errorText: String?

    var body: some View {
        VStack(alignment: .leading) {
            if let userID = matrix.userID {
                HStack {
                    Text(userID)
                    Spacer()
                    Button("Sign Out") { Task { await matrix.signOut() } }
                }
                List(matrix.rooms, selection: $selectedRoomID) { room in
                    Text(room.hasActiveCall ? "\(room.name) (call in progress)" : room.name)
                }
                HStack {
                    TextField("Message", text: $message)
                    Button("Send") { run { try await sendMessage() } }
                        .disabled(selectedRoomID == nil || message.isEmpty)
                }
                callControls
            } else {
                TextField("Homeserver", text: $homeserver)
                TextField("Username", text: $username)
                SecureField("Password", text: $password)
                Button("Sign In") {
                    run { try await matrix.signIn(homeserver: homeserver, username: username, password: password) }
                }
            }
            if let errorText {
                Text(errorText).foregroundStyle(.red)
            }
        }
        .padding()
        .frame(minWidth: 500, minHeight: 400)
    }

    @ViewBuilder private var callControls: some View {
        if call.activeRoomID == nil {
            Button("Join Call") {
                run { if let selectedRoomID { try await call.join(roomID: selectedRoomID) } }
            }
            .disabled(selectedRoomID == nil)
        } else {
            Button("Leave Call") { Task { await call.leave() } }
            ForEach(call.participants) { participant in
                Text("\(participant.id): audio level \(participant.audioLevel.formatted(.number.precision(.fractionLength(2))))")
            }
        }
    }

    private func sendMessage() async throws {
        guard let selectedRoomID else { return }
        try await matrix.send(text: message, toRoom: selectedRoomID)
        message = ""
    }

    private func run(_ action: @escaping () async throws -> Void) {
        Task {
            do {
                try await action()
                errorText = nil
            } catch {
                errorText = "\(error)"
            }
        }
    }
}
