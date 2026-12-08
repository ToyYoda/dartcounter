import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'data/app_state.dart';
import 'data/storage.dart';
import 'ui/app_scope.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final support = await getApplicationSupportDirectory();
  final root = Directory('${support.path}${Platform.pathSeparator}data');
  final state = AppState(Storage(root));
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
