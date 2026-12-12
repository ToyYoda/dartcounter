# Plattformen: Web gepflegt, Android und Windows ruhend

Stand: 12.12.2026

**Gepflegt wird nur noch die Web-Version** (Flutter Web, GitHub Pages:
https://toyyoda.github.io/dartcounter/app/). Android- und Windows-Builds
(APKs, Windows-Zip) werden nicht mehr gebaut und nicht mehr veröffentlicht.
Die letzten Downloads sind die von Release
[v0.2](https://github.com/ToyYoda/dartcounter/releases/tag/v0.2); sie
bleiben erreichbar, bekommen aber keine neuen Funktionen mehr.

Der Code bleibt bewusst plattformneutral, damit Android und Windows später
ohne Umbau wieder dazukommen können:

- Die Ordner `android/` und `windows/` bleiben im Repo und werden nicht
  gelöscht.
- Plattformabhängiges steckt hinter kleinen Weichen (siehe unten). Neue
  Funktionen sollen keine Web-Only-Abkürzungen nehmen, die eine spätere
  App-Version brechen würden: Browser-APIs (`package:web`, `dart:js_interop`)
  nur über bedingte Importe (`if (dart.library.js_interop)`) oder hinter
  `kIsWeb`, nie direkt in gemeinsam genutztem Code.
- `flutter test` prüft die reine Spiellogik und läuft auf jeder Plattform.

## Web: bauen und veröffentlichen

Ergebnis liegt in `docs/app/` und wird von GitHub Pages aus `main/docs`
ausgeliefert. Basis-Pfad ist `/dartcounter/app/`.

**In der Cloud (Standard):** GitHub Action `.github/workflows/web.yml`.
Sie läuft bei jedem Push auf Branches `web/**` oder `claude/web-**`
(oder von Hand über Actions → „Web-Version bauen“ → Run workflow), führt
`flutter test` aus, baut die Web-Version und committet `docs/app/` auf
denselben Branch. Danach Pull Request nach `main`; nach dem Merge ist die
neue Version online.

**Am PC (falls nötig):**

```powershell
powershell -ExecutionPolicy Bypass -File build_web.ps1
```

Das entspricht `flutter build web --release --base-href /dartcounter/app/
--no-web-resources-cdn` und kopiert `build/web` nach `docs/app/`.
Danach committen, pushen, PR nach `main`.

Die Version steht in `pubspec.yaml` (`version: x.y.z+build`) und landet in
`docs/app/version.json`.

Der Server (Cloudflare Worker in `server/`: Online-Signaling, TURN, KI-Modi,
öffentliche Modi, Feedback) ist von der Plattform unabhängig und bleibt wie
er ist (`cd server && npx wrangler deploy`).

## Android oder Windows später wieder nachziehen

### Einmalig: Werkzeuge auf dem PC (Windows x64)

So war der PC bis Version 0.2 eingerichtet:

| Was | Wo / wie |
| --- | --- |
| Flutter SDK (stable) | `C:\src\flutter`, `C:\src\flutter\bin` im Benutzer-PATH |
| JDK 21 (für Android/Gradle) | `C:\src\jdk-21`, Benutzervariable `JAVA_HOME=C:\src\jdk-21` |
| Android SDK | über Android Studio oder Kommandozeilen-Tools; danach `flutter doctor --android-licenses` |
| Visual Studio 2022 (für Windows) | Workload „Desktopentwicklung mit C++“ |
| Windows-Entwicklermodus | Einstellungen → Datenschutz und Sicherheit → Für Entwickler → an. Ohne ihn scheitern Builds mit Plugins (Symlinks). |
| GitHub CLI `gh` | angemeldet (`gh auth login`), für Releases |

Prüfen mit `flutter doctor -v`. Falls eine Shell `JAVA_HOME` nicht kennt
(kam bei Remote-Control-Shells vor), vor dem Build setzen:

```powershell
$env:JAVA_HOME = 'C:\src\jdk-21'
$env:Path = "$env:JAVA_HOME\bin;$env:Path"
```

Optional `flutter config --jdk-dir C:\src\jdk-21`, dann findet Flutter das
JDK immer.

### Vor dem ersten Build nach längerer Pause

```powershell
git pull
flutter upgrade            # optional, wenn Flutter alt ist
flutter pub get
flutter test
```

Wenn sich Flutter stark geändert hat und die Plattformordner nicht mehr
passen, lassen sie sich auffrischen, ohne den eigenen Code anzufassen:

```powershell
flutter create --project-name dartcounter --org de.dartcounter --platforms=windows,android .
```

`flutter create` überschreibt keine vorhandenen Dateien, ergänzt nur
fehlende. Danach `git diff` prüfen. `setup_windows.ps1` macht genau das
plus Tests und Windows-Build.

### Android-APKs bauen

```powershell
flutter build apk --release
flutter build apk --release --split-per-abi
```

Ergebnisse unter `build\app\outputs\flutter-apk\`. Bisherige Dateinamen
für Releases und Webseite:

| Build-Datei | Veröffentlicht als | Hinweis |
| --- | --- | --- |
| `app-release.apk` | `dartcounter.apk` | universell, ca. 89 MB |
| `app-arm64-v8a-release.apk` | `dartcounter-arm64.apk` | für fast alle Handys, ca. 31 MB, auf der Webseite empfohlen |

Am sichersten nach jedem der beiden Befehle die fertige APK gleich unter
ihrem Veröffentlichungsnamen wegkopieren.

Eigenheiten:

- **Signierung:** Release-Builds sind mit dem Debug-Schlüssel signiert
  (`android/app/build.gradle.kts`, `signingConfig = debug`). Das reicht zum
  Seitenladen, aber eine APK von einem anderen PC (anderer Debug-Schlüssel)
  lässt sich nicht über eine installierte drüber installieren; dann erst
  deinstallieren (Daten gehen dabei verloren). Für Play Store oder
  dauerhafte Updates einen eigenen Keystore anlegen (`key.properties`,
  `*.jks`; beides steht schon in `.gitignore`).
- **App-ID:** `de.dartcounter.dartcounter`. Nicht ändern, sonst gilt es als
  andere App.
- **Berechtigungen** (`AndroidManifest.xml`): Internet, Kamera, Mikrofon,
  Audio-Einstellungen, Netzwerkstatus. Gebraucht für Online-Spiel und
  Kamera-Kopplung über `flutter_webrtc`.
- **Versionsnummer:** aus `pubspec.yaml`; vor einem Release `version`
  hochzählen (Build-Nummer `+n` muss steigen, sonst verweigert Android das
  Update).

### Windows-Zip bauen

```powershell
flutter build windows --release
Compress-Archive -Path build\windows\x64\runner\Release\* -DestinationPath dartcounter-windows.zip -Force
```

Der ganze `Release`-Ordner gehört ins Zip (exe, DLLs, `data\`), nicht nur
die `dartcounter.exe`. Entpacken und `dartcounter.exe` starten.

### Release veröffentlichen

Releases und Tags gehen nur über `gh` am PC (die Cloud darf keine anlegen).
Die Webseite verlinkt `releases/latest/download/<Dateiname>`, darum die
Dateinamen ohne Versionsnummer lassen:

```powershell
git tag v0.3
git push origin v0.3
gh release create v0.3 --title "Dart Counter 0.3" --notes "…" `
  dartcounter-arm64.apk dartcounter.apk dartcounter-windows.zip
```

APKs und Zips nie committen (`.gitignore` schließt sie aus).

Danach die Webseite (`docs/index.html`, Abschnitt „Download“ und die
Buttons oben im Kopfbereich) wieder umstellen: Die Download-Links zeigen
derzeit fest auf `releases/download/v0.2/…` und sind als „Version 0.2, wird
nicht mehr aktualisiert“ beschriftet. Zurück auf
`releases/latest/download/…` stellen und die Hinweise entfernen. Die alte
Fassung mit Android-/Windows-Buttons steht in der Git-Historie (Stand vor
diesem Umbau, z. B. `git show bc563f0:docs/index.html`).

### Was zwischen den Plattformen abweicht

| Stelle | Web | Android / Windows |
| --- | --- | --- |
| Speicherung (`lib/platform/json_store*.dart`) | `localStorage` des Browsers | JSON-Dateien im App-Datenordner (`path_provider`) |
| Kamera wechseln (`lib/online/camera_switch.dart`) | Kamera mit anderer Blickrichtung neu öffnen + `replaceTrack` | `Helper.switchCamera` von `flutter_webrtc` |
| Video-Vorschau (`online_session.dart`, `camera_session.dart`) | `srcObject` wird nach dem Aufbau erneut gesetzt | – |
| KI-Modus-Anfrage (`lib/online/ai_rules.dart`) | `text/plain` (vermeidet CORS-Preflight) | `application/json` |
| Gerätename beim Koppeln (`lib/online/pairing.dart`) | „Browser“ | nach Plattform |
| Plugins | `flutter_webrtc`, `wakelock_plus`, `file_picker` laufen überall; auf Android/Windows brauchen sie native Builds (Entwicklermodus, Visual Studio, Gradle) | |

Funktionen, die seit v0.2 nur im Web getestet wurden (beim Nachziehen
besonders prüfen): Spiel gegen Profi inklusive JSON-Import (`file_picker`),
Kamerawechsel-Button, alles, was nach dem 08.12.2026 dazukam.
Online-Spiel, Kamera-Kopplung, KI-Modi und öffentliche Modi lassen sich nur
mit erreichbarem Worker testen (nicht aus der Cloud-Umgebung heraus).
