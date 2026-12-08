import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../ui/app_scope.dart';
import '../ui/theme.dart';
import 'training_game.dart';
import 'training_play_screen.dart';

/// Trainingsbereich: Spieler wählen, Trainingsspiel wählen, Bestwerte sehen.
class TrainingScreen extends StatefulWidget {
  const TrainingScreen({super.key});

  @override
  State<TrainingScreen> createState() => _TrainingScreenState();
}

class _TrainingScreenState extends State<TrainingScreen> {
  String? _playerId;

  Future<void> _addPlayer(AppState state) async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Neuer Spieler'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Name'),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Abbrechen')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text),
              child: const Text('Anlegen')),
        ],
      ),
    );
    if (name == null || name.trim().isEmpty) return;
    final p = state.addPlayer(name);
    setState(() => _playerId = p.id);
  }

  Future<void> _open(AppState state, TrainingInfo info) async {
    final playerId = _playerId;
    if (playerId == null) return;
    final config = await showModalBottomSheet<TrainingConfig>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _StartSheet(info: info),
    );
    if (config == null || !mounted) return;
    final training = state.training;
    if (training.session != null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Laufendes Training verwerfen?'),
          content: Text(
              '${training.session!.config.title} ist noch nicht beendet.'),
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
      if (ok != true || !mounted) return;
      if (training.engine?.isFinished == true) {
        training.finish();
      } else {
        training.abort();
      }
    }
    training.start(playerId, config);
    if (!mounted) return;
    Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const TrainingPlayScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final training = state.training;
    final players = state.activePlayers;
    final theme = Theme.of(context);

    var playerId = _playerId ?? training.lastPlayerId;
    if (playerId == null || !players.any((p) => p.id == playerId)) {
      playerId = players.isEmpty ? null : players.first.id;
    }
    _playerId = playerId;
    final records =
        playerId == null ? const <String, TrainingRecord>{} : training.recordsFor(playerId);
    final session = training.session;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Training'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: RingStripe(height: 1),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('SPIELER',
                  style: theme.textTheme.labelLarge?.copyWith(
                      color: BoardColors.metal, letterSpacing: 2)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final p in players)
                    ChoiceChip(
                      label: Text(p.name),
                      selected: p.id == playerId,
                      onSelected: (_) => setState(() => _playerId = p.id),
                    ),
                  ActionChip(
                    avatar: const Icon(Icons.add, size: 18),
                    label: const Text('Spieler'),
                    onPressed: () => _addPlayer(state),
                  ),
                ],
              ),
              if (players.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                      'Lege einen Spieler an, damit deine Ergebnisse und '
                      'Bestwerte gespeichert werden.'),
                ),
              if (session != null) ...[
                const SizedBox(height: 16),
                Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: const BorderSide(color: BoardColors.gold),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Laufendes Training',
                            style: theme.textTheme.titleMedium),
                        const SizedBox(height: 4),
                        Text('${session.config.title}\n'
                            '${state.nameOf(session.playerId)} · '
                            '${training.engine?.progress ?? ''}'),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton(
                                onPressed: () => Navigator.of(context).push(
                                    MaterialPageRoute(
                                        builder: (_) =>
                                            const TrainingPlayScreen())),
                                child: const Text('Fortsetzen'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            TextButton(
                              onPressed: training.abort,
                              child: const Text('Verwerfen'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Text('SPIELE',
                  style: theme.textTheme.labelLarge?.copyWith(
                      color: BoardColors.metal, letterSpacing: 2)),
              const SizedBox(height: 8),
              for (final info in TrainingInfo.all)
                _GameCard(
                  info: info,
                  records: [
                    for (final v in info.variants)
                      if (records[TrainingConfig(info.game, v.value).key]
                          case final r?)
                        r
                  ],
                  onTap: playerId == null ? null : () => _open(state, info),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GameCard extends StatelessWidget {
  final TrainingInfo info;
  final List<TrainingRecord> records;
  final VoidCallback? onTap;

  const _GameCard({required this.info, required this.records, this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(info.focus.toUpperCase(),
                        style: theme.textTheme.labelSmall?.copyWith(
                            color: BoardColors.gold, letterSpacing: 2)),
                    const SizedBox(height: 2),
                    Text(info.name,
                        style: theme.textTheme.titleLarge?.copyWith(
                            fontFamily: BoardColors.numberFont)),
                    const SizedBox(height: 4),
                    Text(info.short, style: theme.textTheme.bodyMedium),
                    for (final r in records)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '${info.variants.length > 1 ? '${info.variant(r.config.variant).label}: ' : ''}'
                          'Bestwert ${r.best} ${info.unit} · '
                          '${r.played}× gespielt',
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: BoardColors.metal),
                        ),
                      ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: BoardColors.metal),
            ],
          ),
        ),
      ),
    );
  }
}

class _StartSheet extends StatefulWidget {
  final TrainingInfo info;

  const _StartSheet({required this.info});

  @override
  State<_StartSheet> createState() => _StartSheetState();
}

class _StartSheetState extends State<_StartSheet> {
  late int _variant = widget.info.variants.first.value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final info = widget.info;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(info.name, style: theme.textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(info.rules, style: theme.textTheme.bodyMedium),
            if (info.variants.length > 1) ...[
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                children: [
                  for (final v in info.variants)
                    ChoiceChip(
                      label: Text(v.label),
                      selected: v.value == _variant,
                      onSelected: (_) => setState(() => _variant = v.value),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () =>
                  Navigator.pop(context, TrainingConfig(info.game, _variant)),
              icon: const Icon(Icons.play_arrow),
              label: const Text('Starten'),
            ),
          ],
        ),
      ),
    );
  }
}
