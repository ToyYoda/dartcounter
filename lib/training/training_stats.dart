import 'package:flutter/material.dart';

import '../ui/app_scope.dart';
import '../ui/theme.dart';
import 'training_game.dart';

/// Trainings-Bestwerte eines Spielers (für die Spielerstatistik).
class TrainingStatsSection extends StatelessWidget {
  final String playerId;

  const TrainingStatsSection({super.key, required this.playerId});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final records = state.training.recordsFor(playerId);
    final recent = state.training.resultsFor(playerId).take(10).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Training', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        if (records.isEmpty)
          const Text('Noch keine Trainingseinheiten.')
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final info in TrainingInfo.all)
                for (final v in info.variants)
                  if (records[TrainingConfig(info.game, v.value).key]
                      case final r?)
                    SizedBox(
                      width: 170,
                      child: Card(
                        margin: EdgeInsets.zero,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(r.config.title,
                                  style: theme.textTheme.bodySmall),
                              const SizedBox(height: 4),
                              Text('${r.best} ${info.unit}',
                                  style: theme.textTheme.titleLarge
                                      ?.copyWith(color: BoardColors.gold)),
                              Text(
                                  'Ø ${r.average.toStringAsFixed(1)} · ${r.played}×',
                                  style: theme.textTheme.bodySmall
                                      ?.copyWith(color: BoardColors.metal)),
                            ],
                          ),
                        ),
                      ),
                    ),
            ],
          ),
        if (recent.isNotEmpty) ...[
          const SizedBox(height: 12),
          for (final r in recent)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: const Icon(Icons.track_changes),
              title: Text('${_date(r.finishedAt)} · ${r.config.title}'),
              trailing: Text('${r.score} ${r.config.info.unit}'),
            ),
        ],
      ],
    );
  }

  static String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
}
