import Network
import Observation

@MainActor @Observable
final class NetworkModel {
    private(set) var isOffline = false
    private let monitor = NWPathMonitor()

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let offline = path.status != .satisfied
            Task { @MainActor in self?.isOffline = offline }
        }
        monitor.start(queue: .global(qos: .utility))
    }
}
