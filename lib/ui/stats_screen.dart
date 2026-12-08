import 'package:flutter/material.dart';

import '../domain/statistics.dart';
import '../training/training_stats.dart';
import 'app_scope.dart';
import 'responsive.dart';

class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final rows = [
      for (final p in state.players)
        (player: p, stats: state.statsFor(p.id)),
    ]..sort((a, b) => b.stats.average.compareTo(a.stats.average));

    return Scaffold(
      appBar: AppBar(title: const Text('Statistiken')),
      body: rows.isEmpty
          ? const Center(child: Text('Noch keine Spieler angelegt.'))
          : ListView(
              padding: readablePadding(context, EdgeInsets.zero),
              children: [
                for (final r in rows)
                  ListTile(
                    leading: CircleAvatar(
                        child: Text(r.player.name.isEmpty
                            ? '?'
                            : r.player.name[0].toUpperCase())),
                    title: Text(r.player.name +
                        (r.player.archived ? ' (archiviert)' : '')),
                    subtitle: Text(
                        '${r.stats.matchesPlayed} Spiele · ${r.stats.matchesWon} Siege'),
                    trailing: Text('Ø ${r.stats.average.toStringAsFixed(1)}',
                        style: Theme.of(context).textTheme.titleMedium),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) =>
                            PlayerStatsScreen(playerId: r.player.id))),
                  ),
              ],
            ),
    );
  }
}

class PlayerStatsScreen extends StatelessWidget {
  final String playerId;

  const PlayerStatsScreen({super.key, required this.playerId});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.statsFor(playerId);
    final theme = Theme.of(context);

    final tiles = <(String, String)>[
      ('3-Dart-Schnitt', s.average.toStringAsFixed(2)),
      ('First-9-Schnitt', s.first9Average.toStringAsFixed(2)),
      ('Spiele gesamt', '${s.matchesPlayed}'),
      ('Siege gesamt', '${s.matchesWon} (${s.winRate.toStringAsFixed(0)} %)'),
      ('X01-Spiele', '${s.x01Won} / ${s.x01Played} gewonnen'),
      ('Legs gewonnen', '${s.legsWon} / ${s.legsPlayed}'),
      ('Checkout-Quote',
          '${s.checkoutRate.toStringAsFixed(1)} % (${s.checkoutsHit}/${s.checkoutChances})'),
      ('Höchstes Finish', s.highestCheckout == 0 ? '–' : '${s.highestCheckout}'),
      ('Bestes Leg', s.bestLegDarts == null ? '–' : '${s.bestLegDarts} Darts'),
      ('Höchste Aufnahme', '${s.highestTurn}'),
      ('180er', '${s.count180}'),
      ('140+', '${s.count140plus}'),
      ('100+', '${s.count100plus}'),
      ('Darts geworfen', '${s.dartsThrown}'),
      ('Busts', '${s.busts}'),
    ];
    final cricketTiles = <(String, String)>[
      ('Cricket-Spiele', '${s.cricketWon} / ${s.cricketPlayed} gewonnen'),
      ('Marks pro Runde', s.mpr.toStringAsFixed(2)),
    ];

    final history = s.history.reversed.take(30).toList();
    final x01Values = [
      for (final h in s.history)
        if (!h.match.config.isCricket) h.value
    ];

    return Scaffold(
      appBar: AppBar(title: Text(state.nameOf(playerId))),
      body: ListView(
        padding: readablePadding(context, const EdgeInsets.all(16)),
        children: [
          if (s.matchesPlayed == 0)
            const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: Text('Noch keine beendeten Spiele.'),
            ),
          Text('X01', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          _TileWrap(tiles: tiles),
          const SizedBox(height: 24),
          Text('Cricket', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          _TileWrap(tiles: cricketTiles),
          const SizedBox(height: 24),
          TrainingStatsSection(playerId: playerId),
          if (x01Values.length >= 2) ...[
            const SizedBox(height: 24),
            Text('X01-Schnitt-Verlauf', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            SizedBox(
              height: 140,
              child: CustomPaint(
                painter: _TrendPainter(
                  x01Values,
                  theme.colorScheme.primary,
                  theme.colorScheme.outlineVariant,
                ),
                size: Size.infinite,
              ),
            ),
          ],
          if (history.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text('Letzte Spiele', style: theme.textTheme.titleMedium),
            for (final h in history) _HistoryTile(summary: h),
          ],
        ],
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  final MatchSummary summary;

  const _HistoryTile({required this.summary});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final m = summary.match;
    final d = m.startedAt;
    final date =
        '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
    final others = m.playerIds.length == 1
        ? 'Solo'
        : m.playerIds.map(state.nameOf).join(' · ');
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(summary.won ? Icons.emoji_events : Icons.close,
          color: summary.won ? Theme.of(context).colorScheme.tertiary : null),
      title: Text('$date · ${m.config.description}'),
      subtitle: Text(others),
      trailing: Text(summary.valueLabel),
    );
  }
}

/// Einfaches Liniendiagramm des 3-Dart-Schnitts pro Spiel.
class _TrendPainter extends CustomPainter {
  final List<double> values;
  final Color color;
  final Color gridColor;

  _TrendPainter(this.values, this.color, this.gridColor);

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final maxV = values.reduce((a, b) => a > b ? a : b);
    final top = (maxV / 20).ceil() * 20.0;
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var i = 0; i <= 2; i++) {
      final y = size.height * i / 2;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final y = size.height - (top == 0 ? 0 : values[i] / top * size.height);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _TrendPainter old) =>
      old.values != values || old.color != color;
}

class _TileWrap extends StatelessWidget {
  final List<(String, String)> tiles;

  const _TileWrap({required this.tiles});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final t in tiles)
          SizedBox(
            width: 170,
            child: Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.$1, style: theme.textTheme.bodySmall),
                    const SizedBox(height: 4),
                    Text(t.$2, style: theme.textTheme.titleLarge),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
