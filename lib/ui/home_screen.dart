import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../online/pairing.dart';
import '../training/training_game.dart';
import '../training/training_screen.dart';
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

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final current = state.currentMatch;
    final pairing = state.pairing;
    final isCamera = pairing != null && pairing.role == PairRole.camera;

    void open(Widget screen) => Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => screen));

    // Genau eine Kachel ist golden: das, was man jetzt am ehesten will.
    final newGame = _HeroTile(
      primary: current == null && !isCamera,
      onTap: () => open(const NewGameScreen()),
    );
    final playerCount = state.activePlayers.length;
    final matchCount = state.matches.length;
    final proCount = state.proMatches.length;
    final session = state.training.session;
    final training = _MenuTile(
      icon: Icons.track_changes,
      label: 'Training',
      info: session != null
          ? 'Läuft: ${session.config.info.name}'
          : '${TrainingInfo.all.length} Übungen allein',
      onTap: () => open(const TrainingScreen()),
    );
    final online = _MenuTile(
      icon: Icons.videocam,
      label: 'Online spielen',
      info: 'Zu zweit mit Video',
      onTap: () => open(const OnlineScreen()),
    );
    final pro = _MenuTile(
      icon: Icons.emoji_events,
      label: 'Gegen Profi',
      info: proCount == 0
          ? 'Matches nachspielen'
          : proCount == 1
              ? '1 Spiel zur Auswahl'
              : '$proCount Spiele zur Auswahl',
      onTap: () => open(const ProScreen()),
    );
    final publicModes = _MenuTile(
      icon: Icons.public,
      label: 'Öffentliche Modi',
      info: 'Regeln von anderen',
      onTap: () => open(const PublicModesScreen()),
    );
    final players = _MenuTile(
      icon: Icons.people,
      label: 'Spieler',
      info: playerCount == 0 ? 'Noch keine angelegt' : '$playerCount angelegt',
      onTap: () => open(const PlayersScreen()),
    );
    final stats = _MenuTile(
      icon: Icons.bar_chart,
      label: 'Statistiken',
      info: matchCount == 0
          ? 'Noch keine Spiele'
          : matchCount == 1
              ? '1 Spiel gespielt'
              : '$matchCount Spiele gespielt',
      onTap: () => open(const StatsScreen()),
    );
    final top = <Widget>[
      if (current != null)
        _CurrentMatchTile(
          title: current.config.description,
          players: current.playerIds.map(state.nameOf).join(', '),
          onResume: () => open(const GameScreen()),
          onDiscard: () => _confirmAbort(context),
        ),
      if (isCamera)
        _CameraTile(
          partner: pairing.partnerName,
          primary: current == null,
          onTap: () => open(CameraModeScreen(pairing: pairing)),
        ),
    ];

    return Scaffold(
      body: BoardBackground(
        child: SafeArea(
          child: LayoutBuilder(builder: (context, c) {
            final landscape = c.maxWidth > c.maxHeight && c.maxHeight < 560;
            final wide = c.maxWidth >= 640;
            final pad = landscape
                ? 12.0
                : wide
                    ? 24.0
                    : 16.0;
            // Größere Systemschrift braucht höhere Kacheln.
            final textScale =
                MediaQuery.textScalerOf(context).scale(16) / 16;
            final minHeight = (landscape ? 114.0 : 124.0) * textScale;

            Widget row(double height, List<Widget> tiles) => SizedBox(
                  height: height,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, t) in tiles.indexed) ...[
                        if (i > 0) const SizedBox(width: _gap),
                        Expanded(child: t),
                      ],
                    ],
                  ),
                );

            final List<Widget> grid;
            if (wide) {
              // Tablet, Desktop, Handy quer: große Kachel links über zwei
              // Reihen, die übrigen darum herum.
              final header = landscape ? 0.0 : 64.0;
              final free = c.maxHeight - 2 * pad - header - 2 * _gap -
                  top.length * (88 * textScale + _gap);
              final h = math.max(minHeight, math.min(free / 3, 190.0));
              grid = [
                SizedBox(
                  height: 2 * h + _gap,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: newGame),
                      const SizedBox(width: _gap),
                      Expanded(
                        child: Column(
                          children: [
                            row(h, [training, online]),
                            const SizedBox(height: _gap),
                            row(h, [pro, publicModes]),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                row(h, [players, stats]),
              ];
            } else {
              grid = [
                SizedBox(height: 156 * textScale, child: newGame),
                row(minHeight, [training, online]),
                row(minHeight, [pro, publicModes]),
                row(minHeight, [players, stats]),
              ];
            }

            return Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(pad),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1040),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!landscape) ...[
                        Text('Dart Counter',
                            style: Theme.of(context).textTheme.headlineMedium),
                        const SizedBox(height: 16),
                      ],
                      for (final (i, w) in [...top, ...grid].indexed) ...[
                        if (i > 0) const SizedBox(height: _gap),
                        w,
                      ],
                    ],
                  ),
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

/// Abstand zwischen den Kacheln.
const _gap = 10.0;

/// Grundkachel des Startbildschirms.
class _Tile extends StatelessWidget {
  final Widget child;
  final VoidCallback onTap;
  final bool primary;
  final EdgeInsetsGeometry padding;

  const _Tile({
    required this.child,
    required this.onTap,
    this.primary = false,
    this.padding = const EdgeInsets.all(14),
  });

  @override
  Widget build(BuildContext context) {
    final foreground = primary ? BoardColors.black : BoardColors.cream;
    return Semantics(
      container: true,
      button: true,
      child: Material(
        color: primary ? BoardColors.gold : BoardColors.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
              color: primary ? BoardColors.gold : BoardColors.keyLine),
        ),
        child: InkWell(
          onTap: onTap,
          focusColor: foreground.withValues(alpha: 0.18),
          child: DefaultTextStyle.merge(
            style: TextStyle(color: foreground),
            child: IconTheme.merge(
              data: IconThemeData(
                  color: primary ? BoardColors.black : BoardColors.gold),
              child: Padding(padding: padding, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

/// Kachel mit Symbol, Name und einer Zeile zum aktuellen Stand.
class _MenuTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String info;
  final VoidCallback onTap;

  const _MenuTile({
    required this.icon,
    required this.label,
    required this.info,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return _Tile(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 28),
          const Spacer(),
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(info,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 12.5, height: 1.25, color: BoardColors.creamDim)),
        ],
      ),
    );
  }
}

/// Große Kachel „Neues Spiel“ mit angeschnittenem Board.
class _HeroTile extends StatelessWidget {
  final bool primary;
  final VoidCallback onTap;

  const _HeroTile({required this.primary, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return _Tile(
      primary: primary,
      onTap: onTap,
      padding: EdgeInsets.zero,
      child: LayoutBuilder(builder: (context, c) {
        final board = math.min(c.maxHeight * 1.2, c.maxWidth * 0.6);
        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned(
              right: -board * 0.3,
              bottom: -board * 0.24,
              child: ExcludeSemantics(child: Dartboard(size: board)),
            ),
            Positioned(
              left: 18,
              top: 16,
              // Neben dem sichtbaren Teil des Boards.
              width: c.maxWidth - board * 0.7 - 26,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Neues Spiel',
                      style: TextStyle(
                          fontFamily: BoardColors.numberFont,
                          fontWeight: FontWeight.w800,
                          fontSize: 30,
                          height: 1.05)),
                  const SizedBox(height: 8),
                  Text('301, 501, Cricket oder eigene Regeln',
                      style: TextStyle(
                          fontSize: 13.5,
                          height: 1.3,
                          color: primary
                              ? BoardColors.black
                              : BoardColors.creamDim)),
                ],
              ),
            ),
          ],
        );
      }),
    );
  }
}

/// Laufendes Spiel: Antippen setzt fort, daneben „Verwerfen“.
class _CurrentMatchTile extends StatelessWidget {
  final String title;
  final String players;
  final VoidCallback onResume;
  final VoidCallback onDiscard;

  const _CurrentMatchTile({
    required this.title,
    required this.players,
    required this.onResume,
    required this.onDiscard,
  });

  @override
  Widget build(BuildContext context) {
    return _Tile(
      primary: true,
      onTap: onResume,
      padding: const EdgeInsets.fromLTRB(14, 14, 6, 14),
      child: Row(
        children: [
          const Icon(Icons.play_arrow, size: 32),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Spiel fortsetzen',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text('$title\n$players',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, height: 1.3)),
              ],
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: BoardColors.black),
            onPressed: onDiscard,
            child: const Text('Verwerfen'),
          ),
        ],
      ),
    );
  }
}

/// Dieses Gerät ist als Kamera gekoppelt.
class _CameraTile extends StatelessWidget {
  final String partner;
  final bool primary;
  final VoidCallback onTap;

  const _CameraTile(
      {required this.partner, required this.primary, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return _Tile(
      primary: primary,
      onTap: onTap,
      child: Row(
        children: [
          const Icon(Icons.videocam, size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Text('Kamera für $partner',
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}
