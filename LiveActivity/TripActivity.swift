import ActivityKit
import Foundation

/// Live Activity für eine gewählte Verbindung (Sperrbildschirm, Dynamic Island).
/// Inhalt ist statisch; der Countdown läuft über `Text(timerInterval:)` ohne App-Updates.
struct TripActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var line: String
        var from: String
        var platform: String
        var to: String
        var departure: Date
        var arrival: Date
    }
}
