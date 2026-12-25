import Foundation

enum AuthMethod: String, Codable, CaseIterable, Identifiable {
    case privateKey
    case password

    var id: String { rawValue }

    var title: String {
        switch self {
        case .privateKey:
            return "私钥"
        case .password:
            return "密码"
        }
    }
}

struct Connection: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String = ""
    var host: String = ""
    var port: Int = 22
    var username: String = ""
    var authMethod: AuthMethod = .privateKey
    var privateKey: String = ""
    var passphrase: String = ""
    var password: String = ""
    var quickCommands: [String] = Connection.defaultQuickCommands
    var createdAt: Date = Date()

    static let defaultQuickCommands: [String] = [
        "uptime",
        "df -h",
        "free -h",
        "ps aux --sort=-%mem | head -15",
        "uname -a",
        "whoami && pwd && ls -la"
    ]

    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? host : trimmed
    }

    var endpoint: String {
        "\(username)@\(host):\(port)"
    }
}
