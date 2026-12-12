import EVAKit
import EVAUI
import SwiftUI

/// Erster Start: kurz erklären, erste Haltestelle wählen.
struct OnboardingView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(LocationService.self) private var location
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Image("OnboardingIcon").resizable().frame(width: 72, height: 72)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .accessibilityHidden(true)
                Text("Willkommen bei Eki").font(.system(size: 28, weight: .bold))
                Text("Live-Abfahrten für deine Haltestellen: auf dem Home-Screen, als Widget und auf der Watch. Wähle zuerst eine Haltestelle.")
                    .foregroundStyle(PWA.secondary)
                StopSearchView(placeholder: "Haltestelle suchen…") { r in
                    settings.addStop(stopId: r.id, stopName: r.name, lat: r.lat, lon: r.lon)
                    dismiss()
                }
                Button {
                    location.start()
                } label: {
                    Label("Haltestellen in der Nähe anzeigen", systemImage: "location.fill")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                Button("Später") { dismiss() }
                    .frame(maxWidth: .infinity, minHeight: 44).foregroundStyle(PWA.secondary)
            }
            .padding(24)
        }
        .presentationDetents([.large])
    }
}
