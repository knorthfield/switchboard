/// The request to lk-jwt-service (`POST /sfu/get`): a Matrix OpenID token for a LiveKit token.
struct SFUTokenRequest: Encodable, Equatable {
    var room: String
    var openIDToken: OpenIDToken
    var deviceID: String

    struct OpenIDToken: Encodable, Equatable {
        var accessToken: String
        var tokenType: String
        var matrixServerName: String
        var expiresIn: UInt64

        enum CodingKeys: String, CodingKey {
            case accessToken = "access_token"
            case tokenType = "token_type"
            case matrixServerName = "matrix_server_name"
            case expiresIn = "expires_in"
        }
    }

    enum CodingKeys: String, CodingKey {
        case room
        case openIDToken = "openid_token"
        case deviceID = "device_id"
    }
}

/// The LiveKit server address and the token to connect to it.
struct SFUToken: Decodable {
    var url: String
    var jwt: String
}
