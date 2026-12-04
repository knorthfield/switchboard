/// A MatrixRTC call membership in the legacy state-event format.
/// Element Call sends this format in its default ("compatibility") mode.
struct CallMembership: Codable, Equatable {
    static let eventType = "org.matrix.msc3401.call.member"

    /// How long a client can be away before it must send the event again.
    static let defaultExpiryMilliseconds = 14_400_000

    var application = "m.call"
    var callID = ""
    var scope = "m.room"
    var deviceID: String
    var membershipID: String
    var expires = defaultExpiryMilliseconds
    var intent = "video"
    var focusActive = FocusActive()
    var fociPreferred: [Focus]

    struct FocusActive: Codable, Equatable {
        var type = "livekit"
        var focusSelection = "multi_sfu"

        enum CodingKeys: String, CodingKey {
            case type
            case focusSelection = "focus_selection"
        }
    }

    /// Where to get a LiveKit token for the call.
    struct Focus: Codable, Equatable {
        var type = "livekit"
        var serviceURL: String

        enum CodingKeys: String, CodingKey {
            case type
            case serviceURL = "livekit_service_url"
        }
    }

    enum CodingKeys: String, CodingKey {
        case application, scope, expires
        case callID = "call_id"
        case deviceID = "device_id"
        case membershipID = "membershipID"
        case intent = "m.call.intent"
        case focusActive = "focus_active"
        case fociPreferred = "foci_preferred"
    }

    init(userID: String, deviceID: String, serviceURL: String) {
        self.deviceID = deviceID
        membershipID = "\(userID):\(deviceID)"
        fociPreferred = [Focus(serviceURL: serviceURL)]
    }

    /// One state event for each device of a user.
    static func stateKey(userID: String, deviceID: String) -> String {
        "_\(userID)_\(deviceID)_m.call"
    }
}
