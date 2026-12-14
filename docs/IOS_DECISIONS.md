# iOS-App: Entscheidungen & Annahmen

## Vom Auftraggeber bestätigt
- Name «ÖV», Bundle-ID `ch.b65.ov`, App Group `group.ch.b65.ov`.
- Team-ID `NZ323VKN8G` (bezahlter Apple-Developer-Account, in `project.yml`); Simulator-Builds brauchen keine Signierung.
- App-Name: Eki (statt ÖV, wegen App-Store-Risiko).
- Icon: Abfahrtstafel mit Linien 6, 8, 33 (hell und dunkel); die Watch nutzt die helle Variante, weil Dunkel dort schlecht lesbar ist.
- Mindestversionen iOS 17 / watchOS 10; XcodeGen, `project.yml` ist die Quelle, `.xcodeproj` wird nicht eingecheckt.
- Verteilung über TestFlight / App Store Connect (App SKU `eki`, Build-Nummer `CURRENT_PROJECT_VERSION` in `project.yml`, pro Upload erhöhen). Privacy Manifest vorhanden.

## Technische Annahmen
- PWA ist die Spezifikation; Verhalten, Texte und EFA-Eigenheiten stammen aus `src/`.
- EVAKit läuft zusätzlich auf macOS 14, damit `swift build`/`swift test` ohne Simulator funktionieren.
- QR-/Link-Format identisch zur PWA (`?import=<base64(utf8(JSON))>`, kompakte Schlüssel `i,n,la,lo,f`).
- Der ÖV-Assistent (OpenRouter-Chat) der PWA ist in der iOS-App umgesetzt (siehe «ÖV-Assistent und Siri»). Siri/App Intents gibt es zusätzlich.

## Weitere Entscheidungen
- Dunkelmodus: statt PWA-Toggle ein `Appearance`-Picker (System/Hell/Dunkel); Standard folgt dem System.
- «Max. Abfahrten» als Stepper (1–10), Refresh-Intervall 15/30/60/120 s wie in der PWA.
- URL-Schema `ch.b65.ov://` (Import). Universal Links für `ov.b65.ch` bräuchten eine `apple-app-site-association` auf dem Server (die Team-ID ist vorhanden): noch nicht umgesetzt.
- Share-Links von Verbindungen (`/trip/detail?from&to&date&dep`) öffnet die App über `ch.b65.ov://trip/detail?…` als Detail-Sheet (`SharedTripQuery`). Der https-Link öffnet erst in der App, wenn Universal Links (AASA + Team-ID) eingerichtet sind.
- `getDisruptions()` wird vom Siri-Intent «Störungen» genutzt; Störungen pro Verbindung kommen aus den Trip-Daten (`infos`/`hints`).
- iPhone ist die Quelle der Wahrheit: Einstellungen gehen per `WatchConnectivity.applicationContext` (JSON, `WatchSyncCodec`) einseitig auf die Watch. Die Watch lädt Abfahrten selbst via EVAKit und fragt ihren Standort selbst ab.
- Widgets/Complications teilen sich eine Codebasis (`Widgets/Shared`); iOS- und Watch-Bundle unterscheiden sich nur in den Familien. Reload-Policy: 5–20 min (≈ 72 Reloads/Tag), mehrere Timeline-Einträge pro Abfahrt, pro Minute ein Timeline-Eintrag (30 Stück), Restzeit als Minutenlabel. Kein `Text(date, style: .timer/.relative)`: der zählt nach Ablauf hoch. Ohne gewählte Haltestelle zeigen Widget und Watch die nächstgelegene (Liste, Heimhaltestelle, sonst GPS).
- Lokalisierung: Quellsprache Deutsch, `Resources/Localizable.xcstrings` (de + en) wird in alle vier Targets eingebunden. Package-Texte (`String(localized:)`, SwiftUI-Literale) lösen gegen das Haupt-Bundle auf.
- `NSCameraUsageDescription` für den QR-Scanner (VisionKit).

## Verifikationsstand
- Xcode 27.2: `xcodebuild build`/`test` für iPhone, Uhr und Widgets laufen ohne Warnungen. Simulator-Builds müssen **ad-hoc signiert** sein (`CODE_SIGN_IDENTITY=- CODE_SIGNING_ALLOWED=YES`), sonst fehlt die App-Group und Widgets/Watch zeigen keine Daten.
- Im Simulator geprüft: iPhone→Watch-Sync, Watch-App, Home/Planer/Einstellungen hell und dunkel. Nicht geprüft: Komplikation auf dem Zifferblatt, Siri-Ausführung, iCloud-Sync und der korrigierte Watch-Sync auf echten Geräten.

## ÖV-Assistent und Siri
Der Assistent wurde wieder aufgebaut, weil Siri nicht das liefert, was wir wollen (Commit d11461a). Siri bleibt als Ergänzung.
- **Assistent** (`iOS/Features/Assistant/`, `EVAKit/Sources/EVAKit/Assistant.swift`, `OpenRouter.swift`): Chat im iMessage-Stil mit Abfahrts-, Verbindungs- und Störungskarten und Vorschlägen bei Tastatur. Der Nutzer gibt in den Einstellungen seinen eigenen OpenRouter-API-Key und ein Modell ein (nur Modelle mit Tool-Unterstützung). Der Assistent ruft die EFA-Funktionen als Tools auf: `search_stops`, `get_departures`, `plan_trip`, `get_disruptions`, `get_nearest_stop`. Chat-Nachrichten gehen an OpenRouter.
- **Kontext und Skills (Überarbeitung):** `AssistantContext` (Heim-, Monitor-, gespeicherte Haltestellen, Routen, Standort als nächste Haltestelle, Zeit) wird pro Anfrage gebaut und kompakt in den System-Prompt gelegt, damit «hier», «nach Hause» und Haltestellen aus der App ohne Suche funktionieren. Vor dem Sprachmodell laufen feste **Skills** (`AssistantSkills.swift`): Störungen, Abfahrten hier/zuhause/Monitor/gespeicherte Haltestelle, Heimweg – ohne Zeitangabe. Treffer werden direkt über die EFA-Tools beantwortet; alles andere (Zeiten, fremde Orte) übernimmt das Modell. Schalter «Standort und Haltestellen nutzen» in den Einstellungen (Standard an); ohne Schalter bleibt der Kontext leer. An OpenRouter geht nie die Koordinate, nur der Name der nächsten Haltestelle.
- **Einstellungen Assistent:** Status («Wer antwortet?»: OpenRouter, Apple Intelligence oder nicht eingerichtet), Beispiele, Kontext-Übersicht, OpenRouter-Zugang mit expliziter Speichern-/Entfernen-Aktion (Entfernen löscht auch das gewählte Modell), Chatverlauf.
- **Ohne Key (Apple Foundation Models):** Ist kein OpenRouter-Key hinterlegt und Apple Intelligence verfügbar (iOS 26+), läuft der Assistent auf dem Gerät (`EVAKit/Sources/EVAKit/OnDeviceAssistant.swift`, nur iOS, nicht watchOS). Dieselben 5 EFA-Tools, keine Daten verlassen das Gerät. Grenzen: kleines Modell, ~4k Token Kontext → Tool-Ergebnisse auf 1500 Zeichen gekürzt, nur die letzten 5 Nachrichten fliessen ein. Mit Key wird weiterhin OpenRouter genutzt. Testweise eingeführt.
- **Speicherung:** Der API-Key liegt im Schlüsselbund des Geräts (`SecItem`), Modell und Chatverlauf in UserDefaults. Nichts davon gehört zu `SettingsData`, also weder iCloud noch Watch.
- **Siri** (`iOS/Features/Siri/OVIntents.swift`): App Intents mit deutschen Sätzen und gesprochener Antwort: Abfahrten an Haltestelle, Abfahrten in der Nähe (GPS), Verbindung nach B (Start optional: Heimhaltestelle, sonst GPS), Störungen (Linie optional).
- Der Tab-Bar hat 4 Tabs: Abfahrten, ÖV-Assistent, Reiseplaner, Einstellungen.

## Erreichbarkeit (Durchstreichen)
Unerreichbare Abfahrten (Gehzeit > Zeit bis Abfahrt) werden nur auf der Karte der nächstgelegenen Haltestelle ausgegraut/durchgestrichen (`StopCardView.isNearest`, gesetzt in `HomeView`; nicht, wenn eine Nähe-Karte angezeigt wird). Die Gehzeit im Kartenkopf bleibt überall. Offen: die Karte in `StopsMapView` streicht weiterhin pro ausgewählter Haltestelle durch.

## iCloud-Sync und Watch-Sync
- `iOS/App/CloudSync.swift`: gleicht `SettingsData` (JSON, Schlüssel `settings-v1`) über `NSUbiquitousKeyValueStore` zwischen iPhone und iPad ab; letzter Schreiber gewinnt. Frische Installation übernimmt den iCloud-Stand. Entitlement `com.apple.developer.ubiquity-kvstore-identifier` in `project.yml`. Nicht synchronisiert: API-Key, Modell, Chatverlauf, Standort.
- Ein aus iCloud übernommener Stand wird per `onRemote` an Watch und Widgets weitergereicht (`SettingsStore.apply` feuert `onChange` nicht).
- `WatchSync`: das iPhone sendet zusätzlich bei `sessionWatchStateDidChange` (Watch-App wurde installiert/gekoppelt) und bei jedem Aktivwerden der App. Vorher wurde nur bei Änderungen gesendet, und der Push entfiel still, wenn die Watch-App beim Start noch nicht als installiert galt. Die Watch übernimmt beim Aktivieren auch einen bereits empfangenen `receivedApplicationContext`.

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
- Nicht umgesetzt: «Frühere Verbindungen», Onboarding, Anzeige-Umschalter Minuten/Uhrzeit, Endgültiges Icon. (iPad-Layouts sind inzwischen umgesetzt, Commit 8373177.)
