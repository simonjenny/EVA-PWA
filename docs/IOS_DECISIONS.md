# iOS-App: Entscheidungen & Annahmen

## Vom Auftraggeber bestätigt
- Name «ÖV», Bundle-ID `ch.b65.ov`, App Group `group.ch.b65.ov`.
- Team-ID: Platzhalter (leer in `project.yml`); Simulator-Builds brauchen keine Signierung.
- Icon: aus dem PWA-`icon.svg` / `pwa-512x512.png` abgeleitet (Platzhalter-Qualität).
- Mindestversionen iOS 17 / watchOS 10; XcodeGen, `project.yml` ist die Quelle, `.xcodeproj` wird nicht eingecheckt.
- Kein App Store / TestFlight: nur Sideloading. Privacy Manifest trotzdem vorhanden.

## Technische Annahmen
- PWA ist die Spezifikation; Verhalten, Texte und EFA-Eigenheiten stammen aus `src/`.
- EVAKit läuft zusätzlich auf macOS 14, damit `swift build`/`swift test` ohne Simulator funktionieren.
- QR-/Link-Format identisch zur PWA (`?import=<base64(utf8(JSON))>`, kompakte Schlüssel `i,n,la,lo,f`).
- Der Assistent (AssistantView/OpenRouter) der PWA ist nicht Teil des Paritätsumfangs.

## Weitere Entscheidungen
- Dunkelmodus: statt PWA-Toggle ein `Appearance`-Picker (System/Hell/Dunkel); Standard folgt dem System.
- «Max. Abfahrten» als Stepper (1–10), Refresh-Intervall 15/30/60/120 s wie in der PWA.
- URL-Schema `ch.b65.ov://` (Import). Universal Links für `ov.b65.ch` bräuchten eine `apple-app-site-association` auf dem Server und eine Team-ID: ausserhalb des Umfangs.
- Share-Links von Verbindungen (`/trip/detail?from&to&date&dep`) werden erzeugt, in der App aber noch nicht geöffnet (nur Web).
- `getDisruptions()` der PWA wird nur vom Assistenten genutzt und wurde nicht portiert; Störungen pro Verbindung kommen aus den Trip-Daten (`infos`/`hints`).
- iPhone ist die Quelle der Wahrheit: Einstellungen gehen per `WatchConnectivity.applicationContext` (JSON, `WatchSyncCodec`) einseitig auf die Watch. Die Watch lädt Abfahrten selbst via EVAKit und fragt ihren Standort selbst ab.
- Widgets/Complications teilen sich eine Codebasis (`Widgets/Shared`); iOS- und Watch-Bundle unterscheiden sich nur in den Familien. Reload-Policy: 5–20 min (≈ 72 Reloads/Tag), mehrere Timeline-Einträge pro Abfahrt, Restzeit tickt via `Text(date, style: .relative)`.
- Lokalisierung: Quellsprache Deutsch, `Resources/Localizable.xcstrings` (de + en) wird in alle vier Targets eingebunden. Package-Texte (`String(localized:)`, SwiftUI-Literale) lösen gegen das Haupt-Bundle auf.
- `NSCameraUsageDescription` für den QR-Scanner (VisionKit).

## Verifikationsstand (bis Meilenstein 7)
- Auf der Entwicklungsmaschine ist nur die Command Line Tools-Installation vorhanden, **kein vollständiges Xcode** (kein iOS-/watchOS-SDK, kein XCTest).
  `xcodebuild` (iOS/watchOS-Simulator) und `xcodebuild test` konnten deshalb **nicht** ausgeführt werden; Warnungsfreiheit unter iOS/watchOS ist unbestätigt.
- Durchgeführt: `swift build` von EVAKit/EVAUI (macOS-SDK, Swift 6) ohne Warnungen; die 50 XCTest-Tests liefen über einen lokalen Mini-XCTest-Shim (50 Tests, 199 Assertions, 0 Fehler);
  `swiftc -typecheck` der App-/Watch-/Widget-Quellen gegen das macOS-SDK; `xcodegen generate`.
- Blinde Flecken dieser Prüfung (nur von Hand gelesen): `#if os(iOS)`-Code (VisionKit-Scanner, UIPasteboard, `fullScreenCover`), `WatchSync`/WatchConnectivity, `accessory*`-Widgetfamilien, `#Preview`-Makros, Signierung/Embedding der Watch-/Widget-Targets.

## Update: ÖV-Assistent portiert

Der ÖV-Assistent (4. Tab) ist jetzt vollständig portiert: OpenRouter-Client, Tool-Loop (max. 5 Runden, Tools search_stops/get_departures/plan_trip/get_disruptions/get_nearest_stop), `getDisruptions()`, Markdown-Rendering, Verbindungskarten, Einstellungsabschnitt (API-Key im Schlüsselbund, Modellwahl, Verlauf löschen). Frühere Aussagen, der Assistent sei bewusst nicht portiert, gelten nicht mehr. Max-Abfahrten nutzt wie die PWA die Auswahl 1/3/5/7/9. API-Key und Chatverlauf bleiben lokal auf dem iPhone (nicht App Group, nicht Watch).

## Update: PWA-Optik und "In deiner Nähe"
- `EVAUI/Theme.swift` enthält die PWA-Tokens (Farben hell/dunkel, Karten mit shadow-card, 30-pt-Seitentitel). Alle Tabs nutzen eigenen Titel + PWA-Hintergrund; Listen (Einstellungen, Planer, Details) behalten native Zeilen, aber mit PWA-Farben.
- Abweichung von der PWA: die Nähe-Karte zeigt die nächste *nicht konfigurierte* Haltestelle (bis zu 5 Kandidaten), statt sich zu verstecken, wenn die nächste bereits konfiguriert ist.
