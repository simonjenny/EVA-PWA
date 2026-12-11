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
1. **Xcode 16+** installieren (iOS 17 / watchOS 10 SDK), `brew install xcodegen`.
2. `xcodegen generate` im Repo-Root → `OV.xcodeproj` (nicht eingecheckt, `project.yml` ist die Quelle).
3. In `project.yml` `DEVELOPMENT_TEAM` setzen (für Geräte; Simulator braucht keine Signierung). App Group `group.ch.b65.ov` im Developer-Portal anlegen und allen vier Targets zuweisen.
4. Build/Test:
   ```
   xcodebuild -scheme OV -destination 'platform=iOS Simulator,name=iPhone 15' build test
   xcodebuild -scheme OV -destination 'platform=watchOS Simulator,name=Apple Watch Series 9 (45mm)' build
   ```
5. Icon: aktuell aus `pwa-512x512.png` abgeleitet (Platzhalter).

## Verifikation
Xcode 27.2 (iOS-/watchOS-SDK 27.2), `xcodegen generate`:
- ✅ `xcodebuild -scheme OV -destination 'platform=iOS Simulator,name=iPhone 17' build` (inkl. eingebetteter Watch-App, iOS-Widgets, Watch-Widgets): ohne Fehler und Warnungen (Warnungen sind als Fehler gesetzt).
- ✅ `xcodebuild test` (Scheme `OV`): 50 Tests, 0 Fehler; `swift test` im Package ebenfalls grün.
- ✅ `xcodebuild -scheme OVWatch -destination 'generic/platform=watchOS Simulator' build`.
- ⚠️ Nicht geprüft: Lauf im Simulator/auf Gerät (UI, Widget-Konfiguration, Watch-Kopplung/WatchConnectivity, QR-Scanner), Signierung mit Team-ID.

## Offene Punkte
- Xcode-Build/Test (siehe oben), Simulator-/Geräte-Test inkl. Watch-Kopplung und Widget-Konfiguration.
- Team-ID, App-Group-Registrierung, finales Icon.
- Universal Links (`ov.b65.ch`) und In-App-Öffnen von Verbindungs-Share-Links: bräuchten `apple-app-site-association` bzw. Team-ID.
- Englisch: Katalog (`Resources/Localizable.xcstrings`) enthält Übersetzungen; Texte mit Interpolation in Xcode auf korrekte Platzhalter (`%@`/`%lld`) prüfen (Xcode markiert veraltete/neue Einträge).
- Assistent (OpenRouter) und `getDisruptions` der PWA bewusst nicht portiert.
- Watch-Widgets lesen die Einstellungen aus dem App-Group-Container der Watch (nach dem ersten Sync vom iPhone).

## Update: ÖV-Assistent portiert

Der ÖV-Assistent (4. Tab) ist jetzt vollständig portiert: OpenRouter-Client, Tool-Loop (max. 5 Runden, Tools search_stops/get_departures/plan_trip/get_disruptions/get_nearest_stop), `getDisruptions()`, Markdown-Rendering, Verbindungskarten, Einstellungsabschnitt (API-Key im Schlüsselbund, Modellwahl, Verlauf löschen). Frühere Aussagen, der Assistent sei bewusst nicht portiert, gelten nicht mehr. Max-Abfahrten nutzt wie die PWA die Auswahl 1/3/5/7/9. API-Key und Chatverlauf bleiben lokal auf dem iPhone (nicht App Group, nicht Watch).
