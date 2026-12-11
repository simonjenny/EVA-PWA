import EVAKit
import EVAUI
import SwiftUI

/// Suchfeld im PWA-Stil (graue Box mit Lupe) + Ergebnisliste; 350 ms Debounce, ab 2 Zeichen.
/// Gedacht als Inhalt einer `SettingsCard`.
struct StopSearchView: View {
    let placeholder: LocalizedStringKey
    let onSelect: (StopResult) -> Void
    var maxResults = 8
    var client: EFAClient = .live

    @State private var query = ""
    @State private var results: [StopResult] = []
    @State private var searching = false
    @State private var error: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .semibold)).foregroundStyle(PWA.secondary)
                TextField(placeholder, text: $query).font(.system(size: 16)).foregroundStyle(PWA.label)
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(PWA.secondary).frame(width: 44, height: 44)
                    }
                    .padding(.vertical, -8).padding(.trailing, -8)
                    .accessibilityLabel(Text("Eingabe löschen"))
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(PWA.background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(12)

            if searching {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Suche…") }
                    .font(.system(size: 14)).foregroundStyle(PWA.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.bottom, 14)
            } else if let error {
                Text(error).font(.system(size: 14)).foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.bottom, 14)
            } else if query.trimmingCharacters(in: .whitespaces).count >= 2 && results.isEmpty {
                Text("Keine Haltestellen gefunden").font(.system(size: 14)).foregroundStyle(PWA.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.bottom, 14)
            }
            ForEach(results.prefix(maxResults)) { r in
                Divider().overlay(PWA.separator.opacity(0.4))
                Button {
                    onSelect(r)
                    query = ""
                } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(r.name).font(.system(size: 14, weight: .medium)).foregroundStyle(PWA.label).lineLimit(1)
                        if !r.place.isEmpty { Text(r.place).font(.system(size: 12)).foregroundStyle(PWA.secondary).lineLimit(1) }
                    }
                    .padding(.horizontal, 16).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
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
