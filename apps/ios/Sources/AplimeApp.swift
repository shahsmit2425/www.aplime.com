import SwiftUI
import FirebaseCore
import FirebaseAuth
import FirebaseMessaging
import GoogleSignIn
import UserNotifications

extension Notification.Name {
    static let aplimePushToken = Notification.Name("aplimePushToken")
    static let aplimePushOpened = Notification.Name("aplimePushOpened")
}

@MainActor final class NativePushRoute: ObservableObject {
    static let shared = NativePushRoute()
    @Published var notificationID: String?
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate, MessagingDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        Messaging.messaging().delegate = self
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
            DispatchQueue.main.async {
                if Auth.auth().currentUser != nil {
                    Messaging.messaging().isAutoInitEnabled = true
                    application.registerForRemoteNotifications()
                }
            }
        }
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
        Messaging.messaging().apnsToken = token
        Messaging.messaging().token { token, _ in
            if let token { NotificationCenter.default.post(name: .aplimePushToken, object: token) }
        }
    }

    func messaging(_ messaging: Messaging, didReceiveRegistrationToken token: String?) {
        if let token { NotificationCenter.default.post(name: .aplimePushToken, object: token) }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completion: @escaping (UNNotificationPresentationOptions) -> Void) {
        NotificationCenter.default.post(name: .aplimePushOpened, object: nil)
        completion([.banner, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completion: @escaping () -> Void) {
        // A push supplies only an opaque notification ID. Resolve navigation from
        // the signed-in account's authorized workspace, never from a push URL.
        if let id = response.notification.request.content.userInfo["notificationId"] as? String, UUID(uuidString: id) != nil {
            Task { @MainActor in NativePushRoute.shared.notificationID = id }
        }
        NotificationCenter.default.post(name: .aplimePushOpened, object: nil)
        completion()
    }
}

@main
struct AplimeApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    private let configuration: Result<AppConfiguration, Error>

    init() {
        FirebaseApp.configure()
        configuration = Result { try AppConfiguration.load() }
    }

    var body: some Scene {
        WindowGroup {
            switch configuration {
            case .success(let config): RootView(config: config)
            case .failure(let error): ContentUnavailableView("Unable to start Aplime", systemImage: "exclamationmark.triangle", description: Text(error.localizedDescription))
            }
        }
    }
}

struct RootView: View {
    @ObservedObject private var pushRoute = NativePushRoute.shared
    @State private var selectedNotice: NativeNotice?
    @State private var feedback = false
    @State private var resumeIntake = false
    @StateObject private var session: SessionStore
    @StateObject private var connectivity = Connectivity()
    @Environment(\.scenePhase) private var scenePhase
    init(config: AppConfiguration) { _session = StateObject(wrappedValue: SessionStore(config: config)) }

    var body: some View {
        Group {
            if !session.signedIn { SignInView() }
            else if !session.verified { VerificationView() }
            else if session.needsAccount { AccountSetupView() }
            else if session.workspace != nil { MainTabs() }
            else {
                VStack(spacing: 20) {
                    if !session.loadFailed { ProgressView("Loading your account…") }
                    else {
                        Text("Unable to load your account").font(.title2.bold())
                        Button("Try again") { Task { await session.refresh() } }.buttonStyle(.borderedProminent)
                        Button("Sign out") { Task { await session.signOut() } }
                    }
                }
            }
        }
        .environmentObject(session)
        .overlay(alignment: .bottomTrailing) {
            Button { feedback = true } label: { Label("Feedback", systemImage: "bubble.left").font(.caption).padding(8).background(.regularMaterial, in: Capsule()) }
                .padding(.trailing, 12).padding(.bottom, session.workspace == nil ? 12 : 66)
        }
        .sheet(isPresented: $resumeIntake) { NavigationStack { PostProjectView().toolbar { Button("Close") { resumeIntake = false } } }.environmentObject(session) }
        .sheet(isPresented: $feedback) { NavigationStack { NativeFeedback().toolbar { Button("Close") { feedback = false } } }.environmentObject(session) }
        .sheet(item: $selectedNotice) { notice in NavigationStack { NativeNoticeDestination(notice: notice).toolbar { Button("Close") { selectedNotice = nil } } }.environmentObject(session) }
        .safeAreaInset(edge: .top, spacing: 0) {
            if connectivity.offline {
                Label("You're offline. Reconnect to load updates or send messages.", systemImage: "wifi.slash")
                    .font(.footnote).padding(8).frame(maxWidth: .infinity)
                    .background(Color(.secondarySystemBackground))
            }
        }
        .tint(Color(red: 0.02, green: 0.27, blue: 0.98))
        .onOpenURL { _ = GIDSignIn.sharedInstance.handle($0) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await session.refresh() } }
        }
        .onReceive(NotificationCenter.default.publisher(for: .aplimePushToken)) { notification in
            if let token = notification.object as? String { Task { await session.registerPushToken(token) } }
        }
        .onReceive(NotificationCenter.default.publisher(for: .aplimePushOpened)) { _ in Task { await session.refresh(); resolvePush() } }
        .onChange(of: pushRoute.notificationID) { _, _ in Task { await session.refresh(); resolvePush() } }
        .onChange(of: session.workspace?.user.id) { _, id in
            if id != nil {
                if session.pendingIntake != nil {
                    if session.workspace?.user.role == "customer" { resumeIntake = true }
                    else { session.pendingIntake = nil; session.notice = "Only customer accounts can publish a home project." }
                }
                Task { await session.resumePushIfAuthorized(); resolvePush() }
            } else { selectedNotice = nil; resumeIntake = false }
        }
        .alert("Aplime", isPresented: Binding(get: { session.error != nil }, set: { if !$0 { session.error = nil } })) {
            Button("OK") { session.error = nil }
        } message: { Text(session.error ?? "") }
        .alert("Aplime", isPresented: Binding(get: { session.notice != nil }, set: { if !$0 { session.notice = nil } })) {
            Button("OK") { session.notice = nil }
        } message: { Text(session.notice ?? "") }
    }
    private func resolvePush() {
        guard let id = pushRoute.notificationID, session.workspace != nil else { return }
        selectedNotice = session.workspace?.notices?.first { $0.id == id }
        pushRoute.notificationID = nil
    }
}
