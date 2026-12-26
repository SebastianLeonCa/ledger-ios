import Foundation

struct Tokens: Decodable, Sendable {
    let accessToken: String
    let refreshToken: String
}

struct MFAChallenge: Decodable, Sendable {
    let mfaToken: String
}

/// `POST /auth/login` answers 200 with one of two shapes.
enum LoginResponse: Decodable, Sendable {
    case tokens(Tokens)
    case mfaRequired(MFAChallenge)

    private enum CodingKeys: CodingKey {
        case mfaRequired
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if try container.decodeIfPresent(Bool.self, forKey: .mfaRequired) == true {
            self = .mfaRequired(try MFAChallenge(from: decoder))
        } else {
            self = .tokens(try Tokens(from: decoder))
        }
    }
}
