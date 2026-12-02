import XCTest
@testable import AplimeNative

final class ContractTests: XCTestCase {
    func testStartupDecodesPlainStringURLsFromGeneratedPlistFormat() throws {
        for format in [PropertyListSerialization.PropertyListFormat.xml, .binary] {
            let bytes = try PropertyListSerialization.data(fromPropertyList: [
                "apiURL": "https://api.example.invalid",
                "siteURL": "https://web.example.invalid",
                "environment": "stagging",
            ], format: format, options: 0)
            let config = try PropertyListDecoder().decode(AppConfiguration.self, from: bytes)
            XCTAssertEqual(config.apiURL.absoluteString, "https://api.example.invalid")
            XCTAssertEqual(config.siteURL.absoluteString, "https://web.example.invalid")
            XCTAssertEqual(config.environment, "stagging")
        }
    }

    func testActualBundledStartupConfigurationLoads() throws {
        // Runs against the host application's real generated AppConfig.plist in CI.
        let config = try AppConfiguration.load()
        XCTAssertEqual(config.apiURL.scheme, "https")
        XCTAssertEqual(config.siteURL.scheme, "https")
    }

    func testStartupRejectsInvalidOriginsAndUnknownEnvironment() throws {
        for badURL in ["http://api.example.invalid", "https://user:secret@api.example.invalid", "https://api.example.invalid/api", "https://api.example.invalid?token=secret"] {
            let bytes = try PropertyListSerialization.data(fromPropertyList: [
                "apiURL": badURL, "siteURL": "https://web.example.invalid", "environment": "development",
            ], format: .xml, options: 0)
            XCTAssertThrowsError(try PropertyListDecoder().decode(AppConfiguration.self, from: bytes))
        }
        let bytes = try PropertyListSerialization.data(fromPropertyList: [
            "apiURL": "https://api.example.invalid", "siteURL": "https://web.example.invalid", "environment": "staging",
        ], format: .xml, options: 0)
        XCTAssertThrowsError(try PropertyListDecoder().decode(AppConfiguration.self, from: bytes))
    }

    func testWorkspaceAcceptsNullSchedulingAndAdditionalServerFields() throws {
        let json = #"{"user":{"id":"u","name":"Tester","email":"test@example.invalid","role":"customer"},"projects":[{"id":"p","title":"Repair","description":"Description","category":"Plumbing","zip":"08859","status":"requested","propertyType":"home","urgency":"flexible","createdAt":"2026-12-01T00:00:00.000Z","scheduledAt":null,"proId":null}],"leads":[],"uploads":[],"unreadCount":0}"#
        let data = try JSONDecoder().decode(Workspace.self, from: Data(json.utf8))
        XCTAssertTrue(data.projects[0].isActive)
        XCTAssertNil(data.projects[0].scheduledAt)
    }

    func testDiscussionUsesServerSnakeCaseAndNullProject() throws {
        let json = #"{"id":"d","title":"Repair","business":"Business","customer_name":"Customer","project_id":"p","unread_count":2,"unread_notice_ids":[],"read_only":true,"messages":[{"id":"m","sender_id":"u","body":"Hello","created_at":"2026-12-01T00:00:00.000Z","project_id":null}]}"#
        let data = try JSONDecoder().decode(Discussion.self, from: Data(json.utf8))
        XCTAssertEqual(data.name(for: "pro"), "Customer")
        XCTAssertEqual(data.name(for: "customer"), "Business")
        XCTAssertEqual(data.read_only, true)
        XCTAssertNil(data.messages[0].project_id)
    }

    func testHistoryMergeDoesNotDuplicateMessagesOnPollingOrRetry() {
        let first = ChatMessage(id: "1", sender_id: "u", body: "First", created_at: "2026-12-01T00:00:00.000Z", project_id: nil)
        let second = ChatMessage(id: "2", sender_id: "v", body: "Second", created_at: "2026-12-01T00:01:00.000Z", project_id: nil)
        XCTAssertEqual(MessageMerge.merge([second], [first, second]).map(\.id), ["1", "2"])
    }

    func testWebsiteLinksStayOnConfiguredEnvironment() throws {
        let config = AppConfiguration(apiURL: URL(string: "https://api.example.invalid")!, siteURL: URL(string: "https://stagging.example.invalid")!, environment: "stagging")
        let url = config.website("project/abc")
        XCTAssertEqual(url.host, "stagging.example.invalid")
        XCTAssertEqual(url.path, "/app/project/abc")
    }
}
