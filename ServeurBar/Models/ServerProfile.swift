import Foundation

struct ServerProfile: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var ipAddress: String
    var username: String
    var share: String

    init(
        id: UUID = UUID(),
        name: String,
        ipAddress: String,
        username: String = "",
        share: String = ""
    ) {
        self.id = id
        self.name = name
        self.ipAddress = ipAddress
        self.username = username
        self.share = share
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        ipAddress = try container.decode(String.self, forKey: .ipAddress)
        username = try container.decodeIfPresent(String.self, forKey: .username) ?? ""
        share = try container.decodeIfPresent(String.self, forKey: .share) ?? ""
    }

    var normalizedShare: String {
        share.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    var smbURLForMount: URL? {
        var components = URLComponents()
        components.scheme = "smb"
        components.host = ipAddress
        if !normalizedShare.isEmpty {
            components.path = "/\(normalizedShare)"
        }
        return components.url
    }

    var hasCredentials: Bool {
        !username.trimmingCharacters(in: .whitespaces).isEmpty
    }
}
