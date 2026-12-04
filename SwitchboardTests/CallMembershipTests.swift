import Foundation
import Testing
@testable import Switchboard

private func jsonObject(_ value: some Encodable) throws -> NSDictionary {
    try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? NSDictionary)
}

@Test func membershipContentAgreesWithElementCall() throws {
    let membership = CallMembership(userID: "@kris:example.org", deviceID: "ABCDEF",
                                    serviceURL: "https://rtc.example.org/livekit/jwt")
    let expected: NSDictionary = [
        "application": "m.call",
        "call_id": "",
        "scope": "m.room",
        "device_id": "ABCDEF",
        "membershipID": "@kris:example.org:ABCDEF",
        "expires": 14_400_000,
        "m.call.intent": "video",
        "focus_active": ["type": "livekit", "focus_selection": "multi_sfu"],
        "foci_preferred": [["type": "livekit", "livekit_service_url": "https://rtc.example.org/livekit/jwt"]],
    ]
    #expect(try jsonObject(membership) == expected)
}

@Test func membershipStateKeyIsOneForEachDevice() {
    #expect(CallMembership.stateKey(userID: "@kris:example.org", deviceID: "ABCDEF")
        == "_@kris:example.org_ABCDEF_m.call")
}

@Test func tokenRequestAgreesWithTheTokenService() throws {
    let request = SFUTokenRequest(
        room: "!room:example.org",
        openIDToken: .init(accessToken: "secret", tokenType: "Bearer",
                           matrixServerName: "example.org", expiresIn: 3600),
        deviceID: "ABCDEF")
    let expected: NSDictionary = [
        "room": "!room:example.org",
        "openid_token": ["access_token": "secret", "token_type": "Bearer",
                         "matrix_server_name": "example.org", "expires_in": 3600],
        "device_id": "ABCDEF",
    ]
    #expect(try jsonObject(request) == expected)
}
