import 'package:flutter/material.dart';

import '../online/pairing.dart';
import 'app_scope.dart';
import 'camera_mode_screen.dart';
import 'dartboard.dart';
import 'game_screen.dart';
import 'new_game_screen.dart';
import 'online_screen.dart';
import 'players_screen.dart';
import 'pro_screen.dart';
import 'public_modes_screen.dart';
import 'stats_screen.dart';
import 'theme.dart';
import '../training/training_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final current = state.currentMatch;
    final pairing = state.pairing;
    final isCamera = pairing != null && pairing.role == PairRole.camera;
    final theme = Theme.of(context);

    return Scaffold(
      body: BoardBackground(
       child: SafeArea(
        child: LayoutBuilder(builder: (context, c) {
          // Handy quer: Logo links, Menü rechts.
          final landscape = c.maxWidth > c.maxHeight && c.maxHeight < 560;
          List<Widget> header(double board) => [
                Center(child: Dartboard(size: board)),
                const SizedBox(height: 20),
                Text('DART COUNTER',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium),
                const SizedBox(height: 8),
                const Center(
                  child: SizedBox(width: 160, child: RingStripe(height: 3)),
                ),
                const SizedBox(height: 8),
                Text('301 · 501 · Cricket',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: BoardColors.metal)),
              ];
          final menu = <Widget>[
                if (current != null) ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('Laufendes Spiel',
                              style: theme.textTheme.titleMedium),
                          const SizedBox(height: 4),
                          Text(
                              '${current.config.description}\n${current.playerIds.map(state.nameOf).join(', ')}'),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton(
                                  onPressed: () => Navigator.of(context).push(
                                      MaterialPageRoute(
                                          builder: (_) => const GameScreen())),
                                  child: const Text('Fortsetzen'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              TextButton(
                                onPressed: () => _confirmAbort(context),
                                child: const Text('Verwerfen'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (isCamera)
                  _MenuButton(
                    icon: Icons.videocam,
                    label: 'Kamera für ${pairing.partnerName}',
                    primary: true,
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => CameraModeScreen(pairing: pairing))),
                  ),
                _MenuButton(
                  icon: Icons.play_arrow,
                  label: 'Neues Spiel',
                  primary: !isCamera,
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const NewGameScreen())),
                ),
                _MenuButton(
                  icon: Icons.emoji_events,
                  label: 'Gegen Profi',
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const ProScreen())),
                ),
                _MenuButton(
                  icon: Icons.track_changes,
                  label: 'Training',
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const TrainingScreen())),
                ),
                _MenuButton(
                  icon: Icons.public,
                  label: 'Öffentliche Modi',
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const PublicModesScreen())),
                ),
                _MenuButton(
                  icon: Icons.videocam,
                  label: 'Online spielen',
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const OnlineScreen())),
                ),
                _MenuButton(
                  icon: Icons.people,
                  label: 'Spieler',
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const PlayersScreen())),
                ),
                _MenuButton(
                  icon: Icons.bar_chart,
                  label: 'Statistiken',
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const StatsScreen())),
                ),
          ];
          if (landscape) {
            return Row(
              children: [
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: header(
                            (c.maxHeight * 0.45).clamp(90.0, 200.0).toDouble()),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.all(16),
                        children: menu,
                      ),
                    ),
                  ),
                ),
              ],
            );
          }
          // Hochformat; auf Tablets etwas größer.
          final tablet = c.maxWidth >= 700 && c.maxHeight >= 800;
          return Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: tablet ? 560 : 480),
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  SizedBox(height: tablet ? 48 : 24),
                  ...header(tablet ? 280 : 200),
                  const SizedBox(height: 32),
                  ...menu,
                ],
              ),
            ),
          );
        }),
       ),
      ),
    );
  }

  Future<void> _confirmAbort(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Spiel verwerfen?'),
        content: const Text(
            'Das laufende Spiel wird gelöscht und zählt nicht zur Statistik.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Abbrechen')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Verwerfen')),
        ],
      ),
    );
    if (ok == true && context.mounted) AppScope.read(context).abortMatch();
  }
}

class _MenuButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;

  const _MenuButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
  });

  @override
  Widget build(BuildContext context) {
    final child = Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [Icon(icon), const SizedBox(width: 12), Text(label)],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: primary
          ? FilledButton(onPressed: onTap, child: child)
          : OutlinedButton(onPressed: onTap, child: child),
    );
  }
}
