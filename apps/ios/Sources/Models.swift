import Foundation

struct Account: Decodable {
    let id: String
    let name: String
    let email: String
    let role: String
}

struct Project: Decodable, Identifiable {
    let id: String
    let title: String
    let description: String
    let category: String
    let zip: String
    let status: String
    let propertyType: String
    let urgency: String
    let createdAt: String
    let scheduledAt: String?
    let archived: Bool?
    var isActive: Bool { !["completed", "cancelled"].contains(status) && archived != true }
    var statusLabel: String { status.replacingOccurrences(of: "_", with: " ").capitalized }
}

struct Workspace: Decodable {
    let user: Account
    let projects: [Project]
    let leads: [Project]
    let uploads: [ProjectFile]
}

struct ProjectFile: Decodable, Identifiable {
    let id: String
    let projectId: String
    let name: String
    let contentType: String
    let status: String
}

struct ChatMessage: Decodable, Identifiable {
    let id: String
    let sender_id: String
    let body: String
    let created_at: String
    let project_id: String?
}

struct Discussion: Decodable, Identifiable {
    struct Context: Decodable, Identifiable {
        let id: String
        let title: String
    }
    let id: String
    let title: String
    let business: String
    let customer_name: String
    let project_id: String
    let unread_count: Int
    let unread_notice_ids: [String]
    let read_only: Bool?
    let messages: [ChatMessage]
    let projects: [Context]?
    func name(for role: String) -> String { role == "pro" ? customer_name : business }
}

struct MessageHistory: Decodable {
    let messages: [ChatMessage]
    let hasMore: Bool
}

struct OKResponse: Decodable { let ok: Bool }
struct EmptyResponse: Decodable {}
struct FileResponse: Decodable { let url: String }

struct AppConfiguration: Decodable {
    let apiURL: URL
    let siteURL: URL
    let environment: String

    static func load() throws -> Self {
        guard let url = Bundle.main.url(forResource: "AppConfig", withExtension: "plist") else {
            throw APIError(status: 0, message: "App configuration is missing. Rebuild this app.")
        }
        let config = try PropertyListDecoder().decode(Self.self, from: Data(contentsOf: url))
        guard config.apiURL.scheme == "https", config.siteURL.scheme == "https" else {
            throw APIError(status: 0, message: "App configuration is invalid.")
        }
        return config
    }

    func website(_ path: String) -> URL {
        // Only internal, explicitly authored routes reach this method. Never accept a push URL.
        siteURL.appendingPathComponent("app").appendingPathComponent(path)
    }
}

struct APIError: LocalizedError {
    let status: Int
    let message: String
    var errorDescription: String? { message }
}

enum MessageMerge {
    static func merge(_ existing: [ChatMessage], _ incoming: [ChatMessage]) -> [ChatMessage] {
        var byID = Dictionary(existing.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        for message in incoming { byID[message.id] = message }
        return byID.values.sorted { ($0.created_at, $0.id) < ($1.created_at, $1.id) }
    }
}
