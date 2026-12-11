import EVAKit
import EVAUI
import SwiftUI

/// Haltestellensuche mit Autocomplete (350 ms Debounce, ab 2 Zeichen; Port der Suche in SettingsView.vue).
/// Gedacht als Inhalt einer `Section`.
struct StopSearchView: View {
    let placeholder: LocalizedStringKey
    let onSelect: (StopResult) -> Void
    var client: EFAClient = .live

    @State private var query = ""
    @State private var results: [StopResult] = []
    @State private var searching = false
    @State private var error: String?

    var body: some View {
        Group {
            TextField(placeholder, text: $query)
                .autocorrectionDisabled()
                .frame(minHeight: 44)
            if searching {
                HStack(spacing: 8) { ProgressView(); Text("Suche…").foregroundStyle(.secondary) }
            } else if let error {
                Text(error).foregroundStyle(.red)
            } else if query.trimmingCharacters(in: .whitespaces).count >= 2 && results.isEmpty {
                Text("Keine Haltestellen gefunden").foregroundStyle(.secondary)
            }
            ForEach(results.prefix(8)) { r in
                Button {
                    onSelect(r)
                    query = ""
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.name).font(.body)
                        if !r.place.isEmpty { Text(r.place).font(.caption).foregroundStyle(.secondary) }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(r.place.isEmpty ? r.name : "\(r.name), \(r.place)"))
            }
        }
        .task(id: query) { await search() }
    }

    private func search() async {
        let q = query.trimmingCharacters(in: .whitespaces)
        results = []; error = nil
        guard q.count >= 2 else { searching = false; return }
        searching = true
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        do { results = try await client.searchStops(q) }
        catch is CancellationError { return }
        catch { self.error = String(localized: "Suche fehlgeschlagen – bitte erneut versuchen") }
        searching = false
    }
}
