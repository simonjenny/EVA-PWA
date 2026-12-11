import EVAKit
import SwiftUI

/// Haltestelle wählen: Suche mit Autocomplete + „Zuletzt verwendet" (max. 3, wie PWA).
struct StationPicker: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(\.dismiss) private var dismiss
    let title: LocalizedStringKey
    let onSelect: (StopResult) -> Void

    var body: some View {
        NavigationStack {
            List {
                Section { StopSearchView(placeholder: "Haltestelle suchen", onSelect: pick) }
                if !settings.stationHistory.isEmpty {
                    Section("Zuletzt verwendet") {
                        ForEach(settings.stationHistory) { s in
                            Button { pick(s) } label: {
                                Label {
                                    Text(s.place.isEmpty ? s.name : "\(s.name), \(s.place)")
                                } icon: { Image(systemName: "clock") }
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayModeInline()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } } }
        }
    }

    private func pick(_ s: StopResult) {
        settings.addToStationHistory(s)
        onSelect(s)
        dismiss()
    }
}

extension View {
    /// `navigationBarTitleDisplayMode` gibt es nur auf iOS.
    @ViewBuilder func navigationBarTitleDisplayModeInline() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }
}

#Preview {
    StationPicker(title: "Von") { _ in }
        .environment(SettingsStore(persistence: .init(suiteName: "preview-picker")))
}
