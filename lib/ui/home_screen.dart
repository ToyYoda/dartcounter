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

    void open(Widget screen) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    }

    return Scaffold(
      body: BoardBackground(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1056),
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
                children: [
                  if (isCamera)
                    FilledButton.icon(
                      icon: const Icon(Icons.videocam),
                      label: Text('Kamera für ${pairing.partnerName}'),
                      onPressed: () => open(CameraModeScreen(pairing: pairing)),
                    ),
                  if (isCamera) const SizedBox(height: 16),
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
                  _MatchBanner(onStart: () => open(const NewGameScreen())),
                  const SizedBox(height: 26),
                  Text('Spiel & Training', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 14),
                  LayoutBuilder(builder: (context, bounds) {
                    final width = bounds.maxWidth;
                    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
                    final columns = width >= 870 * scale ? 3 : width >= 570 * scale ? 2 : 1;
                    Widget tile(IconData icon, String label, String hint,
                        Color color, Widget screen) {
                      return SizedBox(
                        width: (width - 12 * (columns - 1)) / columns,
                        child: Material(
                          color: BoardColors.surface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: const BorderSide(color: BoardColors.line),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => open(screen),
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                  horizontal: 16, vertical: columns == 1 ? 14 : 22),
                              child: Row(children: [
                                CircleAvatar(
                                  radius: 22,
                                  backgroundColor: color.withValues(alpha: .12),
                                  child: Icon(icon, color: color),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(label, style: theme.textTheme.titleMedium
                                          ?.copyWith(fontWeight: FontWeight.w700)),
                                      const SizedBox(height: 3),
                                      Text(hint, style: theme.textTheme.bodySmall
                                          ?.copyWith(color: BoardColors.metal)),
                                    ],
                                  ),
                                ),
                                const Icon(Icons.chevron_right, color: BoardColors.metal),
                              ]),
                            ),
                          ),
                        ),
                      );
                    }

                    return Wrap(spacing: 12, runSpacing: 12, children: [
                      tile(Icons.track_changes, 'Training', 'Gezielt üben',
                          const Color(0xFF64E4B7), const TrainingScreen()),
                      tile(Icons.videocam_outlined, 'Online spielen', 'Mit Video am Board',
                          const Color(0xFF80C9FF), const OnlineScreen()),
                      tile(Icons.emoji_events_outlined, 'Gegen Profi', 'Echte Partien nachspielen',
                          const Color(0xFFFFCA45), const ProScreen()),
                      tile(Icons.public, 'Öffentliche Modi', 'Spielideen entdecken',
                          const Color(0xFFC5AAFF), const PublicModesScreen()),
                      tile(Icons.people_outline, 'Spieler', 'Profile verwalten',
                          const Color(0xFFFF998E), const PlayersScreen()),
                      tile(Icons.bar_chart, 'Statistiken', 'Leistung im Blick',
                          const Color(0xFF64E4B7), const StatsScreen()),
                    ]);
                  }),
                ],
              ),
            ),
          ),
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

class _MatchBanner extends StatelessWidget {
  final VoidCallback onStart;

  const _MatchBanner({required this.onStart});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, bounds) {
      final wide = bounds.maxWidth >= 620;
      final size = wide ? bounds.maxWidth * .5 : 260.0;
      return ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: ColoredBox(
          color: const Color(0xFF136B59),
          child: Stack(children: [
            Positioned(
              right: wide ? -12 : -110,
              top: wide ? -size * .14 : -18,
              child: ExcludeSemantics(child: Dartboard(size: size)),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: const [
                      Color(0xFF0B252B),
                      Color(0xF5103939),
                      Color(0x00103939),
                    ],
                    stops: [0, wide ? .4 : .54, 1],
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.all(wide ? 40 : 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    child: Text.rich(
                      const TextSpan(text: 'DART', children: [
                        TextSpan(text: '\nCOUNTER',
                            style: TextStyle(color: BoardColors.gold)),
                      ]),
                      style: TextStyle(
                        fontSize: wide ? 68 : 40,
                        fontWeight: FontWeight.w900,
                        fontStyle: FontStyle.italic,
                        height: 1,
                        letterSpacing: -1.6,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text('301  ·  501  ·  Cricket',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 26),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(188, 52),
                    ),
                    onPressed: onStart,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Neues Spiel'),
                  ),
                ],
              ),
            ),
          ]),
        ),
      );
    });
  }
}
