import 'package:flutter/material.dart';

import 'data/app_state.dart';
import 'data/storage.dart';
import 'platform/json_store.dart';
import 'ui/app_scope.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState(Storage(await openJsonStore()));
  await state.load();
  runApp(DartCounterApp(state: state));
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
        debugShowCheckedModeBanner: false,
        theme: DartTheme.build(),
        home: const HomeScreen(),
      ),
    );
  }
}
