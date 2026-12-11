# PR: Native iOS-/watchOS-App (SwiftUI) mit Widgets

Branch `ios-app` → `main`. **Noch kein PR erstellt.** Es wurde nichts nach `main` gepusht und keine PWA-Datei entfernt oder verändert (ausser `.gitignore`).

## Zusammenfassung
Native Umsetzung der PWA «ÖV» (EFA-BW, Basel/BW) mit funktionaler Parität:

| Target | Inhalt |
|---|---|
| `EVAKit` (Swift Package) | EFA-Client (tolerante Codables, Fixtures), Countdown/Urgency (PWA-Schwellen), Linienfarben, SettingsStore (App Group), QR/URL-Code (PWA-kompatibel), Trip-Modelle, `NextDepartures` (Widget-Slots), `WatchSyncCodec` |
| `EVAUI` (Package) | Geteilte SwiftUI-Komponenten (Badge, Countdown, Stop-Karten) |
| `OV` (iOS) | Tabs Home / Reiseplaner / Einstellungen, Trip-Detail, GPS-Sortierung, Haltestelle in der Nähe, Filter, Heimhaltestelle, QR-/Link-Export & -Import, Dark Mode |
| `OVWidgets` | Home (small/medium) + Lock Screen (rectangular/inline/circular), AppIntent-Konfiguration (Haltestelle, optional Linie/Richtung) |
| `OVWatch` | Favoriten/Heim/«In der Nähe», Abfahrten mit Digital-Crown-Scrolling, eigener Standort & Abruf |
| `OVWatchWidgets` | Complications / Smart Stack (corner, circular, rectangular, inline) |

Commits: Meilensteine 1–7 (`git log main..ios-app`).

## Setup
1. Vollständiges **Xcode 16+** installieren (iOS 17 / watchOS 10 SDK), `brew install xcodegen`.
2. `xcodegen generate` im Repo-Root → `OV.xcodeproj` (nicht eingecheckt, `project.yml` ist die Quelle).
3. In `project.yml` `DEVELOPMENT_TEAM` setzen (für Geräte; Simulator braucht keine Signierung). App Group `group.ch.b65.ov` im Developer-Portal anlegen und allen vier Targets zuweisen.
4. Build/Test:
   ```
   xcodebuild -scheme OV -destination 'platform=iOS Simulator,name=iPhone 15' build test
   xcodebuild -scheme OV -destination 'platform=watchOS Simulator,name=Apple Watch Series 9 (45mm)' build
   ```
5. Icon: aktuell aus `pwa-512x512.png` abgeleitet (Platzhalter).

## Verifikation – ehrlicher Stand
Auf der Entwicklungsmaschine war **kein Xcode** installiert (nur Command Line Tools, kein iOS-/watchOS-SDK, kein XCTest). Deshalb:
- ❌ `xcodebuild` iOS/watchOS und `xcodebuild test` **nicht ausgeführt**; Warnungsfreiheit (`SWIFT_TREAT_WARNINGS_AS_ERRORS` ist aktiv) unter iOS/watchOS ist unbestätigt.
- ✅ `swift build` EVAKit/EVAUI ohne Warnungen; 50 Tests über XCTest-Shim grün (50 Tests, 199 Assertions); `swiftc -typecheck` aller App-/Watch-/Widget-Quellen gegen das macOS-SDK; `xcodegen generate`.
- ⚠️ Nur von Hand geprüft: `#if os(iOS)`-Code (VisionKit-Scanner, UIPasteboard), WatchConnectivity (`WatchSync`), `accessory*`-Widgetfamilien, Previews, Embedding/Signierung der Watch-/Widget-Targets.
**Erster Schritt nach dem Merge der Umgebung: Build + Test in Xcode und Warnungen beheben.**

## Offene Punkte
- Xcode-Build/Test (siehe oben), Simulator-/Geräte-Test inkl. Watch-Kopplung und Widget-Konfiguration.
- Team-ID, App-Group-Registrierung, finales Icon.
- Universal Links (`ov.b65.ch`) und In-App-Öffnen von Verbindungs-Share-Links: bräuchten `apple-app-site-association` bzw. Team-ID.
- Englisch: Katalog (`Resources/Localizable.xcstrings`) enthält Übersetzungen; Texte mit Interpolation in Xcode auf korrekte Platzhalter (`%@`/`%lld`) prüfen (Xcode markiert veraltete/neue Einträge).
- Assistent (OpenRouter) und `getDisruptions` der PWA bewusst nicht portiert.
- Watch-Widgets lesen die Einstellungen aus dem App-Group-Container der Watch (nach dem ersten Sync vom iPhone).
