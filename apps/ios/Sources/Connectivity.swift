import SwiftUI
import Network

@MainActor
final class Connectivity: ObservableObject {
    @Published var offline = false
    private let monitor = NWPathMonitor()
    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor in self?.offline = path.status == .unsatisfied }
        }
        monitor.start(queue: DispatchQueue(label: "aplime.connectivity"))
    }
    deinit { monitor.cancel() }
}
