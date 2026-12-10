# Dart Counter

Kostenlose Dart-Counter-App für Windows und Android (Flutter).

## Funktionen (Version 0.1)
- 301 / 501, Double-In und Double-Out jeweils optional, "First to N Legs"
- Beliebig viele Spieler an einem Board, Anwurf wechselt pro Leg
- Eingabe wahlweise pro Dart (Single/Double/Triple, 25/Bull, Miss) oder pro
  Aufnahme als Summe (mit Schnellwahl 26, 41, 45, 60, 81, 85, 100, 140, 180),
  im Spiel jederzeit umschaltbar; Rückgängig
- Cricket (15–20, Bull) in drei Varianten: Standard (Pluspunkte),
  Cut-Throat (Minuspunkte für alle, die die Zahl noch offen haben),
  ohne Punkte
- Finish-Vorschläge (z. B. 121 → T20 T11 D14)
- Laufendes Spiel wird automatisch gespeichert und kann fortgesetzt werden
- Spielerprofile mit Langzeitstatistik: 3-Dart-Schnitt, First-9, Checkout-Quote,
  höchstes Finish, bestes Leg, 180er/140+/100+, Siege, Schnitt-Verlauf;
  Cricket: Siege und Marks pro Runde (MPR)
- Gegen Profi: ein Profi-Spiel (Aufnahmen beider Spieler, selbst erfasst
  oder als JSON importiert, Format siehe `lib/pro/pro_match.dart`)
  nachspielen und dabei die Rolle eines Spielers übernehmen. Der Gegner wirft
  seine echten Aufnahmen; dauert ein Leg länger als im Original, wirft er
  simulierte Aufnahmen passend zu seinem Schnitt (im Spiel als „SIMULIERT“
  markiert). Die App enthält keine Profi-Daten: freie Wurfdaten gibt es
  nicht, kommerzielle Anbieter verbieten das Weitergeben.

## Einrichten
1. Flutter installieren: https://docs.flutter.dev/get-started/install/windows
   (für Windows-Builds: Visual Studio mit "Desktop development with C++";
   für Android: Android Studio / Android SDK).
2. Im Projektordner: `powershell -ExecutionPolicy Bypass -File .\setup_windows.ps1`
   (erzeugt die Plattform-Ordner, führt Tests aus und baut die Windows-App).
3. Android-APK: `flutter build apk --release` → `build\app\outputs\flutter-apk\app-release.apk`

## Architektur
- `lib/domain/` – reine Spiellogik ohne Flutter (testbar).
  Ein Spiel ist nur eine Liste von Wurf-Ereignissen (`GameEvent`);
  `GameEngine.replay` berechnet daraus den Stand. Das ist die Grundlage
  für den späteren Online-Modus: Geräte tauschen nur Ereignisse aus.
- `lib/data/` – Speicherung als JSON im App-Datenordner, App-Zustand.
- `lib/ui/` – Oberfläche (Start, Spieler, Neues Spiel, Spiel, Statistik).

## Später: Online mit Kamera
- Sync: Ereignisse über einen Server (z. B. WebSocket/Firebase) austauschen,
  jeder Wurf trägt `seq` und `playerId`.
- Kamera: WebRTC-Videostream (`flutter_webrtc`) zwischen den Spielern.
