import 'package:dartcounter/data/app_state.dart';
import 'package:dartcounter/data/storage.dart';
import 'package:dartcounter/domain/game_config.dart';
import 'package:dartcounter/platform/json_store.dart';
import 'package:dartcounter/ui/app_scope.dart';
import 'package:dartcounter/ui/home_screen.dart';
import 'package:dartcounter/ui/new_game_screen.dart';
import 'package:dartcounter/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemoryStore implements JsonStore {
  final _data = <String, Object>{};

  @override
  Future<void> init() async {}

  @override
  Future<Object?> read(String name) async => _data[name];

  @override
  Future<void> write(String name, Object json) async => _data[name] = json;

  @override
  Future<void> delete(String name) async => _data.remove(name);

  @override
  Future<List<String>> list(String folder) async =>
      _data.keys.where((k) => k.startsWith('$folder/')).toList();
}

const _labels = [
  'Neues Spiel',
  'Training',
  'Online spielen',
  'Gegen Profi',
  'Öffentliche Modi',
  'Spieler',
  'Statistiken',
];

Future<AppState> _pump(WidgetTester tester, Size size,
    {double textScale = 1, bool match = false}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final state = AppState(Storage(_MemoryStore()));
  await state.load();
  if (match) {
    final a = state.addPlayer('Anna');
    final b = state.addPlayer('Ben');
    state.startMatch(const GameConfig(), [a.id, b.id]);
  }
  await tester.pumpWidget(AppScope(
    state: state,
    child: MaterialApp(
      theme: DartTheme.build(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: const HomeScreen(),
    ),
  ));
  return state;
}

void main() {
  for (final size in const [
    Size(320, 568),
    Size(390, 844),
    Size(844, 390),
    Size(768, 1024),
    Size(1440, 900),
  ]) {
    for (final scale in const [1.0, 1.5]) {
      testWidgets(
          'alle Kacheln ohne Überlauf bei '
          '${size.width.toInt()}x${size.height.toInt()}, Schrift $scale',
          (tester) async {
        await _pump(tester, size, textScale: scale, match: true);
        expect(tester.takeException(), isNull);
        for (final label in _labels) {
          expect(find.text(label), findsOneWidget);
        }
      });
    }
  }

  testWidgets('Kachel „Neues Spiel“ öffnet die Spielauswahl', (tester) async {
    await _pump(tester, const Size(390, 844));
    expect(find.text('Spiel fortsetzen'), findsNothing);
    await tester.tap(find.text('Neues Spiel'));
    await tester.pumpAndSettle();
    expect(find.byType(NewGameScreen), findsOneWidget);
  });

  testWidgets('„Verwerfen“ fragt nach und löscht das laufende Spiel',
      (tester) async {
    final state = await _pump(tester, const Size(390, 844), match: true);
    await tester.tap(find.text('Verwerfen'));
    await tester.pumpAndSettle();
    expect(state.currentMatch, isNotNull);
    await tester.tap(find.widgetWithText(FilledButton, 'Verwerfen'));
    await tester.pumpAndSettle();
    expect(state.currentMatch, isNull);
    expect(find.text('Spiel fortsetzen'), findsNothing);
  });
}
