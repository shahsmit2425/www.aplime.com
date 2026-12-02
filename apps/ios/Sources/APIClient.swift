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
                               body: [String: Any]? = nil, query: [URLQueryItem] = []) async throws -> T {
        guard let user = Auth.auth().currentUser else {
            throw APIError(status: 401, message: "Please sign in again.")
        }
        let uid = user.uid
        let token = try await user.getIDToken()
        var components = URLComponents(url: config.apiURL.appendingPathComponent("api").appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { components.queryItems = query }
        var request = URLRequest(url: components.url!)
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await session.data(for: request)
        try Task.checkCancellation()
        guard Auth.auth().currentUser?.uid == uid else { throw CancellationError() }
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
