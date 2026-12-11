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

## Verifikationsstand (Meilenstein 1)
- Auf der Entwicklungsmaschine ist nur die Command Line Tools-Installation vorhanden, **kein vollständiges Xcode**.
  `xcodebuild` (iOS/watchOS-Simulator, `xcodebuild test`) konnte deshalb nicht ausgeführt werden.
- EVAKit baut mit `swift build` (Swift 6) ohne Warnungen.
- Die 31 XCTest-Tests wurden über einen lokalen Mini-XCTest-Shim ausgeführt (31 Tests, 120 Assertions, 0 Fehler).
- `xcodegen generate` validiert die Projektspezifikation.
