# Dart Counter

Kostenlose Dart-Counter-App (Flutter), gepflegt als **Web-Version**:
https://toyyoda.github.io/dartcounter/app/

Android und Windows werden derzeit nicht mehr gebaut (letzter Stand:
Release v0.2). Der Code und die Ordner `android/` und `windows/` bleiben
erhalten. Wie man die Web-Version baut und wie man Android/Windows später
wieder nachzieht, steht in [PLATTFORMEN.md](PLATTFORMEN.md).

## Funktionen (Version 0.1)
- 301 / 501, Double-In und Double-Out jeweils optional, "First to N Legs"
- Beliebig viele Spieler an einem Board, Anwurf wechselt pro Leg
- Eingabe wahlweise pro Dart (Single/Double/Triple, 25/Bull, Miss) oder pro
  Aufnahme als Summe (mit Schnellwahl 26, 41, 45, 60, 81, 85, 100, 140, 180),
  im Spiel jederzeit umschaltbar; Rückgängig
- Cricket (15–20, Bull) in drei Varianten: Standard (Pluspunkte),
  Cut-Throat (Minuspunkte für alle, die die Zahl noch offen haben),
  ohne Punkte. Jede Variante auch mit zufälligen Zahlen: sechs ausgeloste
  Zahlen statt 15–20, je Leg neu, dazu Bull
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
1. Flutter (stable) installieren: https://docs.flutter.dev/get-started/install
2. `flutter pub get` und `flutter test`
3. Web-Version bauen: `powershell -ExecutionPolicy Bypass -File build_web.ps1`
   (oder in der Cloud über die GitHub Action, siehe
   [PLATTFORMEN.md](PLATTFORMEN.md)). Zum Ausprobieren: `flutter run -d chrome`.

Android/Windows: siehe [PLATTFORMEN.md](PLATTFORMEN.md), Abschnitt
„Android oder Windows später wieder nachziehen“.

## Architektur
- `lib/domain/` – reine Spiellogik ohne Flutter (testbar).
  Ein Spiel ist nur eine Liste von Wurf-Ereignissen (`GameEvent`);
  `GameEngine.replay` berechnet daraus den Stand. Das ist die Grundlage
  für den späteren Online-Modus: Geräte tauschen nur Ereignisse aus.
- `lib/data/` – App-Zustand; `lib/platform/json_store*.dart` speichert JSON
  im Browser (localStorage) bzw. auf Android/Windows im App-Datenordner.
- `lib/ui/` – Oberfläche (Start, Spieler, Neues Spiel, Spiel, Statistik).

## Später: Online mit Kamera
- Sync: Ereignisse über einen Server (z. B. WebSocket/Firebase) austauschen,
  jeder Wurf trägt `seq` und `playerId`.
- Kamera: WebRTC-Videostream (`flutter_webrtc`) zwischen den Spielern.
