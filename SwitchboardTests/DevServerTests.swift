import Foundation
import Testing
@testable import Switchboard

/// Tests against the development server stack (server/dev). They run only on request:
/// TEST_RUNNER_SWITCHBOARD_DEV_SERVER=1 ./test.sh
@Suite(.enabled(if: ProcessInfo.processInfo.environment["SWITCHBOARD_DEV_SERVER"] != nil), .serialized)
@MainActor
struct DevServerTests {
    private func signedInService() async throws -> MatrixService {
        let matrix = MatrixService(keychain: Keychain(service: "com.krisnorthfield.Switchboard.tests"))
        try await matrix.signIn(homeserver: "http://localhost:8008",
                                username: "switchboard", password: "switchboard-dev")
        return matrix
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<100 where !condition() {
            try await Task.sleep(for: .milliseconds(100))
        }
        try #require(condition())
    }

    @Test func signsInListsRoomsAndSendsAMessage() async throws {
        let matrix = try await signedInService()
        #expect(matrix.userID == "@switchboard:localhost")

        try await waitUntil { matrix.rooms.contains { $0.name == "General" } }
        let room = try #require(matrix.rooms.first { $0.name == "General" })
        try await matrix.send(text: "Hello from the Switchboard spike", toRoom: room.id)

        // The send queue sends the message after `send` returns.
        try await Task.sleep(for: .seconds(2))
        await matrix.signOut()
        #expect(matrix.userID == nil)
    }

    /// Joins without the microphone: the permission dialog needs a person.
    @Test func joinsACallAndStaysInIt() async throws {
        let matrix = try await signedInService()
        try await waitUntil { matrix.rooms.contains { $0.name == "General" } }
        let room = try #require(matrix.rooms.first { $0.name == "General" })

        let call = CallService(matrix: matrix)
        try await call.join(roomID: room.id, microphone: false)
        #expect(call.activeRoomID == room.id)

        // Longer than the delayed leave event, so the restarts must work.
        try await Task.sleep(for: .seconds(25))
        try await waitUntil { matrix.rooms.first { $0.id == room.id }?.hasActiveCall == true }

        await call.leave()
        await matrix.signOut()
    }

    /// Needs a second client in the call of the General room that sends audio (Element Web):
    /// TEST_RUNNER_SWITCHBOARD_CALL_PEER=1 with TEST_RUNNER_SWITCHBOARD_DEV_SERVER=1.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["SWITCHBOARD_CALL_PEER"] != nil))
    func hearsASecondClientInACall() async throws {
        let matrix = try await signedInService()
        try await waitUntil { matrix.rooms.contains { $0.name == "General" } }
        let room = try #require(matrix.rooms.first { $0.name == "General" })

        let call = CallService(matrix: matrix)
        try await call.join(roomID: room.id, microphone: false)
        try await waitUntil { call.participants.contains { $0.audioLevel > 0 } }

        // Stays, so that the second client can show this one.
        try await Task.sleep(for: .seconds(15))
        await call.leave()
        await matrix.signOut()
    }
}
