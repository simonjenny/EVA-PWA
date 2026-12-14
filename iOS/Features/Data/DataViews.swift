import EVAKit
import EVAUI
import SwiftUI

struct ExportSheet: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let url = ConfigCode.exportURL(settings.stops)
        NavigationStack {
            VStack(spacing: 16) {
                Text("Zum Teilen mit anderen Personen oder für die Web-App: mit der Kamera-App scannen oder den Link teilen. Eigene Geräte mit derselben Apple-ID gleichen sich automatisch über iCloud ab.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                if settings.stops.isEmpty {
                    ContentUnavailableView("Keine Haltestellen", systemImage: "qrcode")
                } else if let qr = QRCodeImage.make(url) {
                    qr.resizable().scaledToFit().frame(maxWidth: 280)
                        .padding(12).background(.white, in: RoundedRectangle(cornerRadius: 16))
                        .accessibilityLabel(Text("QR-Code mit deinen Haltestellen"))
                    ShareLink(item: url) { Label("Link teilen", systemImage: "square.and.arrow.up").frame(minHeight: 44) }
                        .buttonStyle(.bordered)
                } else {
                    ErrorBox(String(localized: "QR-Code konnte nicht erzeugt werden"))
                }
                Spacer()
            }
            .padding()
            .navigationTitle("Haltestellen teilen")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Schließen") { dismiss() } } }
        }
        .presentationDetents([.large])
    }
}

struct ImportSheet: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var error: String?
    @State private var scanning = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("https://ov.b65.ch/?import=…", text: $text, axis: .vertical)
                        .lineLimit(3...6)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .font(.footnote.monospaced())
                    #if os(iOS)
                    Button { text = UIPasteboard.general.string ?? text } label: {
                        Label("Aus Zwischenablage einfügen", systemImage: "doc.on.clipboard").frame(minHeight: 44)
                    }
                    if QRScanner.isSupported {
                        Button { scanning = true } label: {
                            Label("QR-Code scannen", systemImage: "qrcode.viewfinder").frame(minHeight: 44)
                        }
                    }
                    #endif
                } footer: {
                    Text("Export-URL oder reinen Base64-Code einfügen. Bestehende Haltestellen werden ersetzt – über iCloud auch auf deinen anderen Geräten.")
                }
                if let error { Section { Text(error).foregroundStyle(.red) } }
                Section {
                    Button("Importieren") { run(text) }
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .frame(minHeight: 44)
                }
            }
            .navigationTitle("Haltestellen importieren")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } } }
            #if os(iOS)
            .fullScreenCover(isPresented: $scanning) {
                QRScannerScreen { code in scanning = false; run(code) }
            }
            #endif
        }
    }

    private func run(_ input: String) {
        do {
            settings.replaceStops(try ConfigCode.decode(input))
            dismiss()
        } catch {
            self.error = String(localized: "Ungültiger Code oder Link")
        }
    }
}
