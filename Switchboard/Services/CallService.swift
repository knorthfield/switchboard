import Foundation
import LiveKit
import MatrixRustSDK
import os

/// Calls: the MatrixRTC membership in the Matrix room and the LiveKit media connection.
@MainActor @Observable
final class CallService {
    private(set) var activeRoomID: String?
    private(set) var participants: [CallParticipant] = []

    private let matrix: MatrixService
    private let liveKitRoom = LiveKit.Room()
    private var delayedLeaveID: String?
    private var keepDelayedLeaveTask: Task<Void, Never>?
    private let logger = Logger(subsystem: "com.krisnorthfield.Switchboard", category: "CallService")

    /// The same times as Element Call. If the app stops, the server sends the leave event after the delay.
    private static let delayedLeaveMilliseconds: UInt64 = 18_000
    private static let delayedLeaveRestartInterval = Duration.seconds(4)

    enum CallError: Error {
        case notSignedIn
        case noLiveKitTransport
        case tokenServiceFailed
    }

    init(matrix: MatrixService) {
        self.matrix = matrix
        liveKitRoom.add(delegate: self)
    }

    func join(roomID: String, microphone: Bool = true) async throws {
        guard let client = matrix.client, let room = try client.getRoom(roomId: roomID) else {
            throw CallError.notSignedIn
        }
        let userID = try client.userId()
        let deviceID = try client.deviceId()
        let serviceURL = try await tokenServiceURL(client)
        let token = try await fetchToken(client, serviceURL: serviceURL, roomID: roomID, deviceID: deviceID)

        // Schedule the leave event before the join event, so that a join always has a leave.
        let stateKey = CallMembership.stateKey(userID: userID, deviceID: deviceID)
        let delayedLeaveID = try await room.sendDelayedStateEvent(
            eventType: CallMembership.eventType, stateKey: stateKey, content: "{}",
            delayMs: Self.delayedLeaveMilliseconds, requestConfigOverride: nil)
        let membership = CallMembership(userID: userID, deviceID: deviceID, serviceURL: serviceURL)
        let content = String(decoding: try JSONEncoder().encode(membership), as: UTF8.self)
        _ = try await room.sendStateEventRaw(eventType: CallMembership.eventType, stateKey: stateKey,
                                             content: content, requestConfigOverride: nil)
        self.delayedLeaveID = delayedLeaveID
        activeRoomID = roomID
        keepDelayedLeaveTask = Task { [logger] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.delayedLeaveRestartInterval)
                guard !Task.isCancelled else { return }
                do {
                    try await client.updateDelayedEvent(delayId: delayedLeaveID, action: .restart,
                                                        requestConfigOverride: nil)
                } catch {
                    logger.error("Could not restart the delayed leave event: \(error)")
                }
            }
        }

        do {
            try await liveKitRoom.connect(url: token.url, token: token.jwt)
            if microphone {
                try await liveKitRoom.localParticipant.setMicrophone(enabled: true)
            }
            refreshParticipants()
        } catch {
            await leave()
            throw error
        }
    }

    func leave() async {
        keepDelayedLeaveTask?.cancel()
        await liveKitRoom.disconnect()
        if let delayedLeaveID, let client = matrix.client {
            do {
                // The scheduled leave event goes to the room now.
                try await client.updateDelayedEvent(delayId: delayedLeaveID, action: .send,
                                                    requestConfigOverride: nil)
            } catch {
                logger.error("Could not send the leave event: \(error)")
            }
        }
        delayedLeaveID = nil
        activeRoomID = nil
        participants = []
    }

    private func tokenServiceURL(_ client: Client) async throws -> String {
        for transport in try await client.discoverRtcTransports() ?? [] {
            switch transport {
            case .liveKit(_, let serviceURL?), .legacyLiveKit(_, let serviceURL?): return serviceURL
            default: continue
            }
        }
        throw CallError.noLiveKitTransport
    }

    private func fetchToken(_ client: Client, serviceURL: String, roomID: String,
                            deviceID: String) async throws -> SFUToken {
        let openID = try await client.requestOpenidToken()
        let body = SFUTokenRequest(
            room: roomID,
            openIDToken: .init(accessToken: openID.accessToken, tokenType: openID.tokenType,
                               matrixServerName: openID.matrixServerName, expiresIn: openID.expiresInSeconds),
            deviceID: deviceID)
        guard let url = URL(string: serviceURL)?.appending(path: "sfu/get") else {
            throw CallError.noLiveKitTransport
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw CallError.tokenServiceFailed }
        return try JSONDecoder().decode(SFUToken.self, from: data)
    }

    private func refreshParticipants() {
        participants = liveKitRoom.remoteParticipants.values
            .map { CallParticipant(id: $0.identity?.stringValue ?? "", isSpeaking: $0.isSpeaking,
                                   audioLevel: $0.audioLevel) }
            .sorted { $0.id < $1.id }
    }
}

extension CallService: RoomDelegate {
    nonisolated func room(_ room: LiveKit.Room, participantDidConnect participant: RemoteParticipant) {
        Task { @MainActor in refreshParticipants() }
    }

    nonisolated func room(_ room: LiveKit.Room, participantDidDisconnect participant: RemoteParticipant) {
        Task { @MainActor in refreshParticipants() }
    }

    nonisolated func room(_ room: LiveKit.Room, didUpdateSpeakingParticipants participants: [Participant]) {
        Task { @MainActor in refreshParticipants() }
    }
}
