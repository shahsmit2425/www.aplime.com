import SwiftUI
import FirebaseCore
import FirebaseAuth
import FirebaseMessaging
import GoogleSignIn
import UserNotifications

@MainActor
final class SessionStore: ObservableObject {
    struct PendingIntake {
        var ownerID: String?
        let createdAt = Date()
        let payload: [String: JSONValue]
        let photos: [Data]
    }
    var pendingIntake: PendingIntake?
    @Published var signedIn = false
    @Published var verified = false
    @Published var needsAccount = false
    @Published var workspace: Workspace?
    @Published var discussions: [Discussion] = []
    @Published var error: String?
    @Published var notice: String?
    @Published var busy = false
    @Published var loadFailed = false
    let api: APIClient
    private var authListener: AuthStateDidChangeListenerHandle?
    private var refreshTask: Task<Void, Never>?
    private var epoch = UUID()
    private var refreshID: UUID?
    private var signingOut = false

    init(config: AppConfiguration) {
        api = APIClient(config: config)
        authListener = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            Task { @MainActor in
                guard let self else { return }
                if let pending = self.pendingIntake {
                    if pending.createdAt < Date().addingTimeInterval(-86400) || (pending.ownerID != nil && pending.ownerID != user?.uid) { self.pendingIntake = nil }
                    else if let id = user?.uid { self.pendingIntake?.ownerID = id }
                }
                self.refreshTask?.cancel()
                self.epoch = UUID()
                self.refreshID = nil
                self.workspace = nil
                self.discussions = []
                self.needsAccount = false
                self.loadFailed = false
                self.signedIn = user != nil
                self.verified = user?.isEmailVerified == true
                if self.verified { self.refreshTask = Task { await self.refresh() } }
            }
        }
    }

    func perform(_ action: () async throws -> Void) async {
        guard !busy else { return }
        busy = true
        error = nil
        defer { busy = false }
        do { try await action() }
        catch is CancellationError { }
        catch { self.error = error.localizedDescription }
    }

    func signIn(email: String, password: String) async {
        await perform { _ = try await Auth.auth().signIn(withEmail: email.trimmingCharacters(in: .whitespacesAndNewlines), password: password) }
    }

    func googleSignIn() async {
        await perform {
            guard let clientID = FirebaseApp.app()?.options.clientID,
                  let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive }),
                  let root = scene.windows.first(where: \.isKeyWindow)?.rootViewController else {
                throw APIError(status: 0, message: "Google sign-in is unavailable. Please try again.")
            }
            var presenter = root
            while let next = presenter.presentedViewController { presenter = next }
            GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)
            guard let idToken = result.user.idToken?.tokenString else {
                throw APIError(status: 0, message: "Google did not return a sign-in token.")
            }
            let credential = GoogleAuthProvider.credential(withIDToken: idToken, accessToken: result.user.accessToken.tokenString)
            _ = try await Auth.auth().signIn(with: credential)
        }
    }

    func resetPassword(email: String) async {
        await perform {
            try await Auth.auth().sendPasswordReset(withEmail: email.trimmingCharacters(in: .whitespacesAndNewlines))
            notice = "If an account exists for that email, check your inbox for a reset link."
        }
    }

    func reauthenticate(password: String) async throws {
        guard let user = Auth.auth().currentUser else { throw APIError(status: 401, message: "Sign in again.") }
        if user.providerData.contains(where: { $0.providerID == "password" }) {
            let credential = EmailAuthProvider.credential(withEmail: user.email ?? "", password: password)
            _ = try await user.reauthenticate(with: credential)
        } else {
            guard let clientID = FirebaseApp.app()?.options.clientID,
                  let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive }),
                  var root = scene.windows.first(where: \.isKeyWindow)?.rootViewController else { throw APIError(status: 0, message: "Google sign-in is unavailable.") }
            while let presented = root.presentedViewController { root = presented }
            GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: root)
            guard let token = result.user.idToken?.tokenString else { throw APIError(status: 401, message: "Sign-in was not completed.") }
            _ = try await user.reauthenticate(with: GoogleAuthProvider.credential(withIDToken: token, accessToken: result.user.accessToken.tokenString))
        }
        _ = try await user.getIDToken(forcingRefresh: true)
    }

    func detachPushBeforeRevocation() async throws {
        // Remove this installation while the bearer token still works. Revoking
        // authentication alone does not invalidate an FCM registration token.
        Messaging.messaging().isAutoInitEnabled = false
        if let token = Messaging.messaging().fcmToken {
            let _: OKResponse = try await api.request("push/devices/remove", method: "POST", body: ["token": token])
            try await Messaging.messaging().deleteToken()
        }
        UIApplication.shared.unregisterForRemoteNotifications()
    }

    // Called only after the server has deleted/revoked this account's sessions.
    func endRevokedSession() throws {
        signingOut = true
        defer { signingOut = false }
        Messaging.messaging().isAutoInitEnabled = false
        UIApplication.shared.unregisterForRemoteNotifications()
        try Auth.auth().signOut()
        GIDSignIn.sharedInstance.signOut()
        workspace = nil; discussions = []; signedIn = false
        signingOut = false
    }

    func checkVerification() async {
        await perform {
            guard let user = Auth.auth().currentUser else { return }
            try await user.reload()
            _ = try await user.getIDToken(forcingRefresh: true)
            verified = user.isEmailVerified
            if verified { await refresh() }
            else { notice = "Your email has not been verified yet. Check your inbox." }
        }
    }

    func completeAccount(name: String, role: String) async {
        await perform {
            let _: EmptyResponse = try await api.request("account", method: "POST", body: ["name": name, "role": role])
            needsAccount = false
            await refresh()
        }
    }

    func refresh() async {
        guard signedIn, verified, refreshID == nil else { return }
        let requestID = UUID()
        refreshID = requestID
        let currentEpoch = epoch
        defer { if refreshID == requestID { refreshID = nil } }
        do {
            let data: Workspace = try await api.request("workspace")
            guard epoch == currentEpoch else { return }
            workspace = data
            loadFailed = false
            needsAccount = false
            let threads: [Discussion] = try await api.request("discussions", query: [URLQueryItem(name: "preview", value: "true")])
            guard epoch == currentEpoch else { return }
            discussions = threads
            error = nil
        } catch is CancellationError { }
        catch {
            guard epoch == currentEpoch else { return }
            if let apiError = error as? APIError, apiError.status == 428 { needsAccount = true }
            else {
                loadFailed = true
                if let apiError = error as? APIError, [401, 403].contains(apiError.status) {
                    workspace = nil
                    discussions = []
                }
                self.error = error.localizedDescription
            }
        }
    }

    func enableNotifications() async {
        await perform {
            let allowed = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])
            guard allowed else {
                notice = "Notifications are disabled. You can enable them in iPhone Settings → Notifications → Aplime."
                return
            }
            Messaging.messaging().isAutoInitEnabled = true
            UIApplication.shared.registerForRemoteNotifications()
            notice = "Notification permission enabled. Registration will finish when Apple provides the device token."
        }
    }

    func registerPushToken(_ token: String) async {
        guard workspace != nil, !signingOut else { return }
        do {
            let _: OKResponse = try await api.request("push/devices", method: "POST", body: ["token": token, "platform": "ios"])
        } catch { self.error = "Push registration failed: \(error.localizedDescription)" }
    }

    func resumePushIfAuthorized() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        guard workspace != nil, !signingOut, settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
        Messaging.messaging().isAutoInitEnabled = true
        UIApplication.shared.registerForRemoteNotifications()
        if let token = Messaging.messaging().fcmToken { await registerPushToken(token) }
    }

    func signOut() async {
        await perform {
            signingOut = true
            defer { signingOut = false }
            // If server removal fails, require Firebase token invalidation before
            // ending the session. Network errors are shown instead of claiming success.
            Messaging.messaging().isAutoInitEnabled = false
            if let token = Messaging.messaging().fcmToken {
                let _: OKResponse? = try? await api.request("push/devices/remove", method: "POST", body: ["token": token])
                try await Messaging.messaging().deleteToken()
            }
            UIApplication.shared.unregisterForRemoteNotifications()
            try Auth.auth().signOut()
            GIDSignIn.sharedInstance.signOut()
            refreshTask?.cancel()
            epoch = UUID()
            refreshID = nil
            workspace = nil
            discussions = []
            signedIn = false
            verified = false
            needsAccount = false
        }
    }
}
