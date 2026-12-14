import Foundation

/// iPhone → Watch: komplette `SettingsData` als JSON im applicationContext (letzter Stand gewinnt).
public enum WatchSyncCodec {
    static let key = "settings"

    public static func encode(_ data: SettingsData) -> [String: Any]? {
        guard let raw = try? JSONEncoder().encode(data) else { return nil }
        return [key: raw]
    }

    public static func decode(_ context: [String: Any]) -> SettingsData? {
        guard let raw = context[key] as? Data else { return nil }
        return try? JSONDecoder().decode(SettingsData.self, from: raw)
    }
}

#if canImport(WatchConnectivity)
import WatchConnectivity
import os

/// Aktiviert die WCSession. Auf dem iPhone: `push` bei jeder Änderung; auf der Watch: übernimmt den Stand in den Store.
@MainActor
public final class WatchSync: NSObject, WCSessionDelegate {
    private let store: SettingsStore
    /// UserDefaults-Schlüssel (Watch): Zeitpunkt des letzten Empfangs vom iPhone.
    public nonisolated static let lastSyncKey = "watch-last-sync"
    /// Wird nach Empfang aufgerufen (Watch: Widget-Timelines neu laden).
    public var onReceive: (@MainActor () -> Void)?

    public init(store: SettingsStore) {
        self.store = store
        super.init()
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Nur sinnvoll auf dem iPhone; ohne gekoppelte Watch ein No-op.
    public func push(_ data: SettingsData) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated,
              let ctx = WatchSyncCodec.encode(data) else { return }
        #if os(iOS)
        guard WCSession.default.isPaired, WCSession.default.isWatchAppInstalled else { return }
        #endif
        do { try WCSession.default.updateApplicationContext(ctx) } catch {
            Logger(subsystem: "ch.b65.ov", category: "WatchSync").error("updateApplicationContext: \(error.localizedDescription)")
        }
    }

    // MARK: WCSessionDelegate

    public nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        #if os(iOS)
        // Beim Start einmal den aktuellen Stand senden.
        if state == .activated { Task { @MainActor in self.push(self.store.data) } }
        #else
        // Watch: bereits angekommenen Stand übernehmen, falls der Callback verpasst wurde.
        if state == .activated { receive(session.receivedApplicationContext) }
        #endif
    }

    #if os(iOS)
    /// Watch-App wurde installiert/gekoppelt → Stand senden.
    public nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in self.push(self.store.data) }
    }
    #endif

    private nonisolated func receive(_ ctx: [String: Any]) {
        guard let data = WatchSyncCodec.decode(ctx) else { return }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: WatchSync.lastSyncKey)
        Task { @MainActor in
            self.store.apply(data)
            self.onReceive?()
        }
    }

    public nonisolated func session(_ session: WCSession, didReceiveApplicationContext ctx: [String: Any]) {
        receive(ctx)
    }

    #if os(iOS)
    public nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    public nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    #endif
}
#endif
