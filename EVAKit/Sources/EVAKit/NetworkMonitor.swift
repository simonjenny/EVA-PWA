import Foundation
import Network
import Observation

/// Online-/Offline-Status für die Statuszeile (PWA: `navigator.onLine`).
@MainActor @Observable
public final class NetworkMonitor {
    public private(set) var isOnline = true
    @ObservationIgnored private let monitor = NWPathMonitor()

    public init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor in self?.isOnline = online }
        }
        monitor.start(queue: DispatchQueue(label: "ch.b65.ov.network"))
    }

    deinit { monitor.cancel() }
}
