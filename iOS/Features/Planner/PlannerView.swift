import SwiftUI

/// Platzhalter bis Meilenstein 4 (Reiseplaner).
struct PlannerView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView("Reiseplaner", systemImage: "arrow.triangle.turn.up.right.diamond",
                                   description: Text("Kommt in einem der nächsten Schritte."))
                .navigationTitle("Reiseplaner")
        }
    }
}
