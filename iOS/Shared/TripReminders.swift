import ActivityKit
import EVAKit
import Foundation
import UserNotifications

/// Erinnerung und Live Activity für eine Verbindung (nur App-Target).
@MainActor
enum TripReminders {
    static let leadMinutes = 5

    private static func departureDate(_ trip: Trip) -> Date? { trip.departure?.dateTime?.actual }

    /// Erinnerung nur sinnvoll, solange die Abfahrt mehr als `leadMinutes` entfernt ist.
    static func canRemind(_ trip: Trip) -> Bool {
        (departureDate(trip)?.timeIntervalSinceNow ?? 0) > Double(leadMinutes) * 60
    }

    static func isScheduled(_ trip: Trip) async -> Bool {
        await UNUserNotificationCenter.current().pendingNotificationRequests().contains { $0.identifier == trip.id }
    }

    /// Plant eine lokale Mitteilung `leadMinutes` vor Abfahrt. false: Erlaubnis fehlt oder Abfahrt zu nah.
    static func schedule(_ trip: Trip) async -> Bool {
        guard let dep = departureDate(trip), dep.timeIntervalSinceNow > Double(leadMinutes) * 60 else { return false }
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return false }
        let first = trip.transitLegs.first
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Gleich los: \(first?.line ?? "") ab \(trip.departure?.name ?? "")")
        content.body = String(localized: "Abfahrt \(trip.departure?.dateTime?.label ?? "") – in \(leadMinutes) Minuten.")
        content.sound = .default
        let fire = dep.addingTimeInterval(-Double(leadMinutes) * 60)
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fire)
        let req = UNNotificationRequest(identifier: trip.id, content: content,
                                        trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false))
        return (try? await center.add(req)) != nil
    }

    static func cancel(_ trip: Trip) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [trip.id])
    }

    /// Startet die Live Activity; false, wenn nicht erlaubt oder keine Abfahrtszeit.
    static func startLiveActivity(_ trip: Trip) -> Bool {
        guard ActivityAuthorizationInfo().areActivitiesEnabled, let dep = departureDate(trip),
              let arr = trip.arrival?.dateTime?.actual, let leg = trip.transitLegs.first else { return false }
        let state = TripActivityAttributes.ContentState(
            line: leg.line.isEmpty ? leg.modeLabel : leg.line, from: trip.departure?.name ?? "",
            platform: trip.departure?.platform ?? "", to: trip.arrival?.name ?? "", departure: dep, arrival: arr)
        return (try? Activity.request(attributes: TripActivityAttributes(),
                                      content: .init(state: state, staleDate: arr), pushType: nil)) != nil
    }
}
