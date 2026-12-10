# CleanDock

Eine moderne, minimalistische, native macOS-App (Swift & SwiftUI) als Ersatz-Dock am unteren Bildschirmrand – **ohne Finder-Symbol**, **ohne Papierkorb** und ohne eigenes App-Icon im macOS-Dock.

## Funktionen

- **Rahmenloses Overlay-Fenster (`NSPanel`)**: Schwebend (`.floating`), nicht-aktivierend (`.nonactivatingPanel`), auf allen Spaces sichtbar (`[.canJoinAllSpaces, .stationary, .ignoresCycle]`), dynamische Breite und zentriert am unteren Bildschirmrand (`NSScreen.main?.visibleFrame`, 8 px Abstand).
- **Menüleisten-App (`LSUIElement = true`)**: Steuerung über das Menüleisten-Icon (`MenuBarExtra`) oder per Rechtsklick auf den Dock-Hintergrund (*Einstellungen*, *App hinzufügen*, *Beenden*).
- **Nur relevante Apps**: Zeigt ausschließlich angepinnte Lieblings-Apps und aktuell laufende `.regular`-Apps – **kein Finder** und **kein Papierkorb**.
- **Drag & Drop**:
  - `.app`-Bundles direkt auf das Dock ziehen, um sie dauerhaft anzupinnen (gespeichert in `UserDefaults`).
  - Icons direkt im Dock per Drag & Drop umsortieren (laufende Apps können so auch direkt in den angepinnten Bereich gezogen werden).
  - Dateien und Ordner (`public.file-url`) direkt auf ein App-Icon ziehen, um sie über `NSWorkspace.shared.open(_:withApplicationAt:configuration:)` mit der jeweiligen App zu öffnen (inkl. visuellem Highlight).
- **Rechtsklick-Kontextmenü pro App**: *Im Dock behalten / Aus dem Dock entfernen*, *Beenden* (falls aktiv), *Sofort beenden*.
- **Darstellung & Verhalten**:
  - **8 kuratierte Dock-Themes** mit visueller Vorschau-Galerie (*macOS Glas*, *Frostig Hell*, *Obsidian*, *Liquid Pill*, *Nordic Frost*, *Neon Cyber*, *Warm Amber*, *Minimal Klar*).
  - **Aktivitäts-Anzeige** (*Punkt*, *Strich*, *Aus*) und **Hover-Vergrößerung** (*Aus*, *Dezent*, *Stark*) frei wählbar.
  - **Icon-Größe** stufenlos einstellbar (`32–72 px`).
  - **Automatisches Ausblenden** von CleanDock nach einstellbarer Verzögerung (`0,5–15 s`) mit sofortigem Einblenden am unteren Bildschirmrand (auch beim Drag & Drop aus dem Finder).
  - **Autostart nach dem Hochfahren** (nativ via `SMAppService.mainApp` mit LaunchAgent-Fallback).
- **Standard-macOS-Dock ausblenden, verkleinern & sicher wiederherstellen**:
  - Schalter zum Ausblenden des Apple-Docks (`autohide = true`, `autohide-delay = 1000`).
  - Option zum extremen Verkleinern (`tilesize = 1`, `magnification = false`) inkl. automatischer Sicherung deiner ursprünglichen Dock-Größe.
  - Sicherheits-Button **„Standard-Dock sofort wiederherstellen“** und Option **„Beim Beenden von CleanDock Standard-Dock wiederherstellen“** (`applicationWillTerminate`).

## Installation (Fertiges DMG)

1. Lade das aktuelle `CleanDock-*.dmg` aus den [GitHub Releases](https://github.com/uWiiiDev/CleanDock/releases) herunter.
2. Öffne das DMG und ziehe **CleanDock.app** in den Ordner **Applications**.
3. Starte CleanDock aus dem Programme-Ordner.

> **Hinweis zu Gatekeeper (Ad-hoc-Signatur):** Da die App nicht über ein kostenpflichtiges Apple-Developer-Zertifikat notarisiert ist, muss sie beim ersten Start ggf. über *Rechtsklick → Öffnen* oder *Systemeinstellungen → Datenschutz & Sicherheit → Dennoch öffnen* freigegeben werden.

## Selbst kompilieren

Voraussetzung: macOS 13.0+ sowie Xcode oder die Apple Command Line Tools (`xcode-select --install`).

### Option A: Direkt im Terminal (Swift Package Manager)
```bash
git clone https://github.com/uWiiiDev/CleanDock.git
cd CleanDock

# App-Bundle bauen:
./Scripts/build_app.sh
open build/CleanDock.app

# Oder direkt als DMG paketieren:
./Scripts/build_dmg.sh
```

### Option B: Mit Xcode
1. Öffne `CleanDock.xcodeproj` in Xcode.
2. Wähle das Schema **CleanDock** und Ziel **My Mac**.
3. Starte mit **⌘R**.

> **Hinweis zur App Sandbox:** Die App Sandbox ist in `CleanDock/CleanDock.entitlements` bewusst deaktiviert (`com.apple.security.app-sandbox = false`), damit CleanDock `/usr/bin/defaults` und `/usr/bin/killall` zum Ausblenden/Wiederherstellen des Standard-Docks ausführen darf.

## Notfall-Wiederherstellung des Apple-Docks per Terminal

Falls das Standard-macOS-Dock jemals manuell zurückgesetzt werden soll:
```bash
defaults delete com.apple.dock autohide-delay
defaults delete com.apple.dock tilesize
defaults write com.apple.dock autohide -bool false
killall Dock
```

## Lizenz

Veröffentlicht unter der [MIT-Lizenz](LICENSE).
