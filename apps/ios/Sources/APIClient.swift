import Foundation
import FirebaseAuth

final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil) // Never forward a Firebase bearer token to a redirected host.
    }
}

@MainActor
final class APIClient {
    let config: AppConfiguration
    private let session: URLSession
    init(config: AppConfiguration) {
        self.config = config
        let settings = URLSessionConfiguration.ephemeral
        settings.timeoutIntervalForRequest = 30
        settings.urlCache = nil
        self.session = URLSession(configuration: settings, delegate: NoRedirects(), delegateQueue: nil)
    }

    func request<T: Decodable>(_ path: String, method: String = "GET",
                               body: [String: Any]? = nil, query: [URLQueryItem] = [],
                               imageData: Data? = nil, anonymous: Bool = false) async throws -> T {
        let publicRead = method == "GET" && ["intake/form", "intake/locations/autocomplete", "intake/locations/details", "intake/locations/zip"].contains(path)
        guard !anonymous || (path == "feedback" && method == "POST") || publicRead else { throw URLError(.badURL) }
        let user = Auth.auth().currentUser
        guard anonymous || user != nil else {
            throw APIError(status: 401, message: "Please sign in again.")
        }
        let uid = user?.uid
        let token = anonymous ? nil : try await user?.getIDToken()
        var components = URLComponents(url: config.apiURL.appendingPathComponent("api").appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { components.queryItems = query }
        var request = URLRequest(url: components.url!)
        request.httpMethod = method
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        if let imageData {
            request.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
            request.httpBody = imageData
        }
        let (data, response) = try await session.data(for: request)
        try Task.checkCancellation()
        guard anonymous || Auth.auth().currentUser?.uid == uid else { throw CancellationError() }
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        guard (200..<300).contains(http.statusCode) else {
            let server = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let message = server?["error"] as? String
            throw APIError(status: http.statusCode,
                message: message ?? (http.statusCode == 429 ? "Too many requests. Please try again shortly." : "Unable to complete this request (\(http.statusCode))."))
        }
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch { throw APIError(status: 0, message: "The server returned an unexpected response. Please update the app or try again.") }
    }
}
