import Foundation

struct Account: Decodable {
    struct Settings: Decodable { let emailAlerts: Bool?; let emailCategories: [String: Bool]? }
    let id: String
    let name: String
    let email: String
    let role: String
    let settings: Settings?
}

struct Project: Decodable, Identifiable {
    let allowedActions: [String]?
    let intake: [String: String]?
    let address: String?
    let placeId: String?
    let addressUnit: String?
    let proposedAt: String?
    let proposedBy: String?
    let cancellationRequestId: String?
    let cancellationReason: String?
    let pauseReason: String?
    let awardAccepted: Bool?
    let version: Int?
    let customerId: String?
    let proId: String?
    let budgetMin: Int?
    let budgetMax: Int?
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
    let profiles: [Professional]?
    let saved: [String]?
    let quotes: [Estimate]?
    let tickets: [SupportTicket]?
    let reviews: [NativeReview]?
    let notices: [NativeNotice]?
    let blocked: [String]?
    let discoveryRequirements: [String]?
    let membershipActive: Bool?
    let discoveryMode: String?
}

struct Professional: Decodable, Identifiable {
    struct Hours: Codable { var start: String; var end: String }
    let details: [String: JSONValue]?
    let serviceCategories: [String]?
    let weeklyHours: [String: Hours]?
    let timeZone: String?
    let available: Bool?
    let availability: [String]?
    let serviceRadiusMiles: Int?
    let address: String?
    let placeId: String?
    let reviewStatus: String?
    let reviewNote: String?
    let suspensionNote: String?
    struct Photo: Decodable, Identifiable { let id: String; let slot: String; let url: String }
    let id: String
    let business: String
    let category: String
    let bio: String
    let zip: String
    let rate: Double
    let rating: Double
    let reviewCount: Int
    let verified: Bool
    let images: [Photo]?
    let matchedProjectIds: [String]?
    let discoverable: Bool?
}

struct Estimate: Decodable, Identifiable {
    let projectTitle: String?
    let laborAmount: Int?
    let materialsAmount: Int?
    let estimatedDays: Int?
    let expiresAt: String?
    let assessmentRequired: Bool?
    let id: String
    let projectId: String
    let proId: String
    let revision: Int
    let amount: Int?
    let description: String
    let exclusions: String
    let timeline: String
    let status: String
}

struct SupportTicket: Decodable, Identifiable {
    let id: String; let subject: String; let body: String; let status: String; let resolution: String?
}

struct Meeting: Decodable, Identifiable {
    let proposedAt: String?; let proposedBy: String?; let instant: Bool?
    let id: String; let projectId: String; let title: String; let business: String
    let startsAt: String; let mode: String; let status: String; let version: Int
    let customerId: String; let proId: String
}

struct ProjectFile: Decodable, Identifiable {
    let userId: String?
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
    let customer_id: String?
    let aliases: [String]?
    let pro_id: String?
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

struct NativeNotice: Decodable, Identifiable {
    let id: String; let title: String; let body: String; let read: Bool
    let targetPage: String; let targetId: String?; let createdAt: String
}
struct NativeReview: Decodable, Identifiable {
    let id: String; let projectId: String?; let proId: String?; let rating: Int
    let body: String; let reply: String?; let reviewer: String?; let createdAt: String
    let photos: [ReviewPhoto]?
}
struct ReviewPhoto: Decodable, Identifiable {
    let slot: Int; let url: String
    var id: Int { slot }
}

// Preserves optional business details/export data without coercing numbers to strings.
enum JSONValue: Codable {
    case string(String), number(Double), bool(Bool), array([JSONValue]), object([String: JSONValue]), null
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode([JSONValue].self) { self = .array(v) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .bool(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .object(let v): try c.encode(v)
        case .null: try c.encodeNil()
        }
    }
    var displayText: String {
        switch self {
        case .string(let value): return value
        case .number(let value): return value.formatted()
        case .bool(let value): return value ? "Yes" : "No"
        default: return ""
        }
    }
    var text: String { if case .string(let v) = self { return v }; return "" }
    var value: Any {
        switch self {
        case .string(let v): return v
        case .number(let v): return v
        case .bool(let v): return v
        case .array(let v): return v.map(\.value)
        case .object(let v): return v.mapValues(\.value)
        case .null: return NSNull()
        }
    }
}

struct AppConfiguration: Decodable {
    let apiURL: URL
    let siteURL: URL
    let environment: String

    static func load() throws -> Self {
        guard let url = Bundle.main.url(forResource: "AppConfig", withExtension: "plist") else {
            throw APIError(status: 0, message: "App configuration is missing. Rebuild this app.")
        }
        do {
            return try PropertyListDecoder().decode(Self.self, from: Data(contentsOf: url))
        } catch {
            throw APIError(status: 0, message: "This build contains invalid app configuration. Install the latest Aplime build from TestFlight.")
        }
    }

    func website(_ path: String) -> URL {
        // Only internal, explicitly authored routes reach this method. Never accept a push URL.
        siteURL.appendingPathComponent("app").appendingPathComponent(path)
    }
}

extension AppConfiguration {
    private enum CodingKeys: String, CodingKey { case apiURL, siteURL, environment }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        // prepare.py writes plist strings. Foundation's URL Codable representation
        // in a property list is not a plain string, so decode the wire format first.
        func origin(_ key: CodingKeys) throws -> URL {
            let value = try values.decode(String.self, forKey: key)
            guard let parts = URLComponents(string: value), parts.scheme == "https",
                  let host = parts.host, !host.isEmpty,
                  parts.user == nil, parts.password == nil,
                  parts.query == nil, parts.fragment == nil,
                  parts.path.isEmpty || parts.path == "/", let url = parts.url else {
                throw DecodingError.dataCorruptedError(forKey: key, in: values, debugDescription: "Expected an HTTPS origin.")
            }
            return url
        }
        apiURL = try origin(.apiURL)
        siteURL = try origin(.siteURL)
        environment = try values.decode(String.self, forKey: .environment)
        guard ["development", "stagging", "production"].contains(environment) else {
            throw DecodingError.dataCorruptedError(forKey: .environment, in: values, debugDescription: "Unknown app environment.")
        }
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
