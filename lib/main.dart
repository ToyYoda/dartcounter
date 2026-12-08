import 'package:flutter/material.dart';

import 'data/app_state.dart';
import 'data/storage.dart';
import 'online/pairing.dart';
import 'platform/json_store.dart';
import 'ui/app_scope.dart';
import 'ui/camera_mode_screen.dart';
import 'ui/home_screen.dart';
import 'ui/pairing_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState(Storage(await openJsonStore()));
  await state.load();
  runApp(DartCounterApp(state: state));
  _openPairLink(state);
}

final _navigatorKey = GlobalKey<NavigatorState>();

/// Web: Link aus dem Kopplungs-QR-Code (…/app/?pair=CODE) öffnet direkt
/// das Koppeln bzw. – wenn schon gekoppelt – den Kamera-Modus.
void _openPairLink(AppState state) {
  final raw = Uri.base.queryParameters['pair'];
  if (raw == null) return;
  final code = normalizePairCode(raw);
  if (!isValidPairCode(code)) return;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final nav = _navigatorKey.currentState;
    if (nav == null) return;
    final pairing = state.pairing;
    final Widget screen =
        pairing != null && pairing.role == PairRole.camera && pairing.pairId == code
            ? CameraModeScreen(pairing: pairing)
            : PairCameraScreen(initialCode: code);
    nav.push(MaterialPageRoute(builder: (_) => screen));
  });
}

class DartCounterApp extends StatelessWidget {
  final AppState state;

  const DartCounterApp({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: MaterialApp(
        title: 'Dart Counter',
        navigatorKey: _navigatorKey,
        debugShowCheckedModeBanner: false,
        theme: DartTheme.build(),
        home: const HomeScreen(),
      ),
    );
  }
}
