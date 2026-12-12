# iOS-App: Entscheidungen & Annahmen

## Vom Auftraggeber bestätigt
- Name «ÖV», Bundle-ID `ch.b65.ov`, App Group `group.ch.b65.ov`.
- Team-ID: Platzhalter (leer in `project.yml`); Simulator-Builds brauchen keine Signierung.
- App-Name: Eki (statt ÖV, wegen App-Store-Risiko).
- Icon: Abfahrtstafel mit Linien 6, 8, 33 (hell und dunkel); die Watch nutzt die helle Variante, weil Dunkel dort schlecht lesbar ist.
- Mindestversionen iOS 17 / watchOS 10; XcodeGen, `project.yml` ist die Quelle, `.xcodeproj` wird nicht eingecheckt.
- Kein App Store / TestFlight: nur Sideloading. Privacy Manifest trotzdem vorhanden.

## Technische Annahmen
- PWA ist die Spezifikation; Verhalten, Texte und EFA-Eigenheiten stammen aus `src/`.
- EVAKit läuft zusätzlich auf macOS 14, damit `swift build`/`swift test` ohne Simulator funktionieren.
- QR-/Link-Format identisch zur PWA (`?import=<base64(utf8(JSON))>`, kompakte Schlüssel `i,n,la,lo,f`).
- Der ÖV-Assistent (OpenRouter-Chat) der PWA wurde bewusst durch Siri/App Intents ersetzt (siehe unten).

## Weitere Entscheidungen
- Dunkelmodus: statt PWA-Toggle ein `Appearance`-Picker (System/Hell/Dunkel); Standard folgt dem System.
- «Max. Abfahrten» als Stepper (1–10), Refresh-Intervall 15/30/60/120 s wie in der PWA.
- URL-Schema `ch.b65.ov://` (Import). Universal Links für `ov.b65.ch` bräuchten eine `apple-app-site-association` auf dem Server und eine Team-ID: ausserhalb des Umfangs.
- Share-Links von Verbindungen (`/trip/detail?from&to&date&dep`) öffnet die App über `ch.b65.ov://trip/detail?…` als Detail-Sheet (`SharedTripQuery`). Der https-Link öffnet erst in der App, wenn Universal Links (AASA + Team-ID) eingerichtet sind.
- `getDisruptions()` wird vom Siri-Intent «Störungen» genutzt; Störungen pro Verbindung kommen aus den Trip-Daten (`infos`/`hints`).
- iPhone ist die Quelle der Wahrheit: Einstellungen gehen per `WatchConnectivity.applicationContext` (JSON, `WatchSyncCodec`) einseitig auf die Watch. Die Watch lädt Abfahrten selbst via EVAKit und fragt ihren Standort selbst ab.
- Widgets/Complications teilen sich eine Codebasis (`Widgets/Shared`); iOS- und Watch-Bundle unterscheiden sich nur in den Familien. Reload-Policy: 5–20 min (≈ 72 Reloads/Tag), mehrere Timeline-Einträge pro Abfahrt, pro Minute ein Timeline-Eintrag (30 Stück), Restzeit als Minutenlabel. Kein `Text(date, style: .timer/.relative)`: der zählt nach Ablauf hoch. Ohne gewählte Haltestelle zeigen Widget und Watch die nächstgelegene (Liste, Heimhaltestelle, sonst GPS).
- Lokalisierung: Quellsprache Deutsch, `Resources/Localizable.xcstrings` (de + en) wird in alle vier Targets eingebunden. Package-Texte (`String(localized:)`, SwiftUI-Literale) lösen gegen das Haupt-Bundle auf.
- `NSCameraUsageDescription` für den QR-Scanner (VisionKit).

## Verifikationsstand
- Xcode 27.2: `xcodebuild build`/`test` für iPhone, Uhr und Widgets laufen ohne Warnungen. Simulator-Builds müssen **ad-hoc signiert** sein (`CODE_SIGN_IDENTITY=- CODE_SIGNING_ALLOWED=YES`), sonst fehlt die App-Group und Widgets/Watch zeigen keine Daten.
- Im Simulator geprüft: iPhone→Watch-Sync, Watch-App, Home/Planer/Einstellungen hell und dunkel. Nicht geprüft: Komplikation auf dem Zifferblatt, Siri-Ausführung, echtes Gerät (Personal Team nötig).

## Siri statt ÖV-Assistent
`iOS/Features/Siri/OVIntents.swift`: App Intents mit deutschen Sätzen und gesprochener Antwort: Abfahrten an Haltestelle, Abfahrten in der Nähe (GPS), Verbindung nach B (Start optional: Heimhaltestelle, sonst GPS), Störungen (Linie optional). OpenRouter, Chatverlauf und API-Key-Einstellungen entfallen; der Tab-Bar hat 3 Tabs.

## Design: Liquid Glass
`pwaCard` (EVAUI/Theme.swift) ist eine Glaskarte: ab iOS/watchOS 26 `glassEffect`, sonst Material (Deployment-Ziel bleibt iOS 17), bei «Transparenz reduzieren» deckend. Haltestellenkarten sind mit den Linienfarben getönt, der Seitenhintergrund ist ein Farbverlauf, die Uhr-Zeilen sind wie das Widget getönt. Ersetzt die frühere 1:1-PWA-Optik; die Funktion bleibt gleich.

## Weitere Updates
- Watch zeigt «Zuletzt synchronisiert» bzw. «Noch keine Daten vom iPhone»; Smart-Stack-Relevanz (watchOS 11): Widget rückt bei 150 m um eine gespeicherte Haltestelle nach oben.
- UI-Rauchtest `OVUITests` (drei Tabs, Screenshots als Anhang) neben den Package-Tests.

## Kundensicht-Paket (Dez 2026)
- Abfahrtstafel: «+N» bei Verspätung, Gleis/Steig, Störungsbanner pro Haltestelle (Meldung betrifft Haltestellenname oder gezeigte Linie; BVB-Feed, alle 5 min), Karte der Haltestellen, Anpinnen (`Stop.pinned`, zuoberst).
- Planer: Verspätung in Liste und Detail, «Spätere Verbindungen», gespeicherte Routen (max. 8, lange drücken löscht), «Mein Standort» als Start, «Jetzt», Optionen Umstiege/Tempo (`maxChanges`, `changeSpeed` von EFA).
- Verbindung: lokale Erinnerung 5 min vor Abfahrt und Live Activity (statisch, Countdown via `Text(timerInterval:)`, kein Push-Update). Beides nur im Simulator gebaut, nicht auf dem Gerät geprüft.
- «Fällt aus»: `Departure.cancelled` aus `realtimeTripStatus` (TRIP_CANCELLED), rot in der Zeile, ohne Countdown.
- Nicht umgesetzt: «Frühere Verbindungen», Onboarding, Anzeige-Umschalter Minuten/Uhrzeit, Endgültiges Icon, iPad-Layout.
