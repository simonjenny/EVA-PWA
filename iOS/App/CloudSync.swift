import EVAKit
import Foundation

/// iCloud-Abgleich der Einstellungen über den Key-Value-Store (letzter Schreiber gewinnt).
@MainActor
final class CloudSync {
    private static let key = "settings-v1"
    private let kvs = NSUbiquitousKeyValueStore.default
    private let store: SettingsStore
    /// Nach Übernahme eines iCloud-Stands (`apply` feuert `onChange` nicht): Watch/Widgets nachziehen.
    var onRemote: (@MainActor () -> Void)?
    private var observer: NSObjectProtocol?

    init(store: SettingsStore) {
        self.store = store
        observer = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: kvs, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { _ = self?.pull() }
        }
        kvs.synchronize()
        // Frische Installation: iCloud-Stand holen; sonst lokalen Stand hochladen.
        if store.data == SettingsData(), pull() { return }
        push(store.data)
    }

    func push(_ data: SettingsData) {
        guard let raw = try? JSONEncoder().encode(data) else { return }
        kvs.set(raw, forKey: Self.key)
        kvs.synchronize()
    }

    /// `true`, wenn ein Stand aus iCloud übernommen wurde.
    @discardableResult
    private func pull() -> Bool {
        guard let raw = kvs.data(forKey: Self.key),
              let data = try? JSONDecoder().decode(SettingsData.self, from: raw),
              data != store.data else { return false }
        store.apply(data)
        onRemote?()
        return true
    }
}
