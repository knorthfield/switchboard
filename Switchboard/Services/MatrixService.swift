import Foundation
import MatrixRustSDK
import os

/// The only access to the Matrix SDK for chat: session, sync, room list and messages.
@MainActor @Observable
final class MatrixService {
    private(set) var userID: String?
    private(set) var rooms: [RoomSummary] = []

    /// For `CallService` only. Views must not use it.
    private(set) var client: Client?

    private var syncService: SyncService?
    private var roomListEntries: RoomListEntriesWithDynamicAdaptersResult?
    private var roomListTask: Task<Void, Never>?
    private var sdkRooms: [Room] = []

    private let keychain: Keychain
    private let logger = Logger(subsystem: "com.krisnorthfield.Switchboard", category: "MatrixService")
    private static let sessionAccount = "session"

    init(keychain: Keychain = Keychain()) {
        self.keychain = keychain
    }

    // MARK: Session

    func signIn(homeserver: String, username: String, password: String) async throws {
        let storeKey = Data((0..<32).map { _ in UInt8.random(in: .min ... .max) })
        let storeFolder = UUID().uuidString
        let client = try await makeClient(homeserver: homeserver, storeFolder: storeFolder, storeKey: storeKey)
        try await client.login(username: username, password: password,
                               initialDeviceName: "Switchboard (Mac)", deviceId: nil)
        let stored = StoredSession(session: try client.session(), storeFolder: storeFolder, storeKey: storeKey)
        try keychain.save(try JSONEncoder().encode(stored), account: Self.sessionAccount)
        try await start(client)
    }

    /// Signs in again with the session from the Keychain, if there is one.
    func restoreSession() async {
        guard let data = keychain.read(account: Self.sessionAccount),
              let stored = try? JSONDecoder().decode(StoredSession.self, from: data) else { return }
        do {
            let client = try await makeClient(homeserver: stored.homeserverURL,
                                              storeFolder: stored.storeFolder, storeKey: stored.storeKey)
            try await client.restoreSession(session: stored.session)
            try await start(client)
        } catch {
            logger.error("Could not restore the session: \(error)")
        }
    }

    /// Removes the device from the server, then the local stores and the Keychain item.
    func signOut() async {
        roomListTask?.cancel()
        await syncService?.stop()
        try? await client?.logout()
        if let data = keychain.read(account: Self.sessionAccount),
           let stored = try? JSONDecoder().decode(StoredSession.self, from: data) {
            try? FileManager.default.removeItem(at: Self.storeURL(folder: stored.storeFolder))
        }
        keychain.delete(account: Self.sessionAccount)
        client = nil
        syncService = nil
        roomListEntries = nil
        sdkRooms = []
        rooms = []
        userID = nil
    }

    private static func storeURL(folder: String) -> URL {
        URL.applicationSupportDirectory.appending(path: "Sessions/\(folder)")
    }

    private func makeClient(homeserver: String, storeFolder: String, storeKey: Data) async throws -> Client {
        let folder = Self.storeURL(folder: storeFolder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = SqliteStoreBuilder(dataPath: folder.appending(path: "data").path,
                                       cachePath: folder.appending(path: "cache").path)
            .key(key: storeKey)
        return try await ClientBuilder()
            .serverNameOrHomeserverUrl(serverNameOrUrl: homeserver)
            .sqliteStore(config: store)
            .slidingSyncVersionBuilder(versionBuilder: .discover)
            .build()
    }

    // MARK: Sync and room list

    private func start(_ client: Client) async throws {
        let syncService = try await client.syncService().finish()
        await syncService.start()
        let roomList = try await syncService.roomListService().allRooms()

        let (updates, listener) = SDKListener<[RoomListEntriesUpdate]>.stream()
        let entries = roomList.entriesWithDynamicAdapters(pageSize: 200, listener: listener)
        _ = entries.controller().setFilter(kind: .nonLeft)
        roomListTask = Task { [weak self] in
            for await update in updates {
                self?.apply(update)
            }
        }

        self.client = client
        self.syncService = syncService
        roomListEntries = entries
        userID = try client.userId()
    }

    private func apply(_ updates: [RoomListEntriesUpdate]) {
        for update in updates {
            switch update {
            case .append(let values): sdkRooms.append(contentsOf: values)
            case .clear: sdkRooms.removeAll()
            case .pushFront(let value): sdkRooms.insert(value, at: 0)
            case .pushBack(let value): sdkRooms.append(value)
            case .popFront: sdkRooms.removeFirst()
            case .popBack: sdkRooms.removeLast()
            case .insert(let index, let value): sdkRooms.insert(value, at: Int(index))
            case .set(let index, let value): sdkRooms[Int(index)] = value
            case .remove(let index): sdkRooms.remove(at: Int(index))
            case .truncate(let length): sdkRooms.removeLast(sdkRooms.count - Int(length))
            case .reset(let values): sdkRooms = values
            }
        }
        rooms = sdkRooms.map {
            RoomSummary(id: $0.id(), name: $0.displayName() ?? $0.id(), hasActiveCall: $0.hasActiveRoomCall())
        }
    }

    // MARK: Messages

    func send(text: String, toRoom roomID: String) async throws {
        guard let room = try client?.getRoom(roomId: roomID) else { return }
        _ = try await room.timeline().send(msg: messageEventContentFromMarkdown(md: text))
    }
}

/// What the Keychain keeps for one signed-in account.
private struct StoredSession: Codable {
    var accessToken: String
    var refreshToken: String?
    var userID: String
    var deviceID: String
    var homeserverURL: String
    var oauthData: String?
    var slidingSyncVersion: String
    var storeFolder: String
    var storeKey: Data

    init(session: Session, storeFolder: String, storeKey: Data) {
        accessToken = session.accessToken
        refreshToken = session.refreshToken
        userID = session.userId
        deviceID = session.deviceId
        homeserverURL = session.homeserverUrl
        oauthData = session.oauthData
        slidingSyncVersion = switch session.slidingSyncVersion {
        case .none: "none"
        case .unstable: "unstable"
        case .stable: "stable"
        }
        self.storeFolder = storeFolder
        self.storeKey = storeKey
    }

    var session: Session {
        let version: SlidingSyncVersion = switch slidingSyncVersion {
        case "stable": .stable
        case "unstable": .unstable
        default: .none
        }
        return Session(accessToken: accessToken, refreshToken: refreshToken, userId: userID,
                       deviceId: deviceID, homeserverUrl: homeserverURL, oauthData: oauthData,
                       slidingSyncVersion: version)
    }
}
