import 'package:flutter/material.dart';

import '../ui/app_scope.dart';
import '../ui/dartboard.dart';
import '../ui/theme.dart';
import 'training_engine.dart';
import 'training_game.dart';
import 'training_pad.dart';
import '../ui/responsive.dart';

/// Spielt eine laufende Trainingseinheit.
class TrainingPlayScreen extends StatelessWidget {
  const TrainingPlayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final training = state.training;
    final session = training.session;
    final engine = training.engine;

    if (session == null || engine == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Kein laufendes Training.')),
      );
    }

    final info = session.config.info;
    final defaultMultiplier = switch (engine) {
      Bobs27Engine() => 2,
      AroundTheClockEngine(mode: final m) when m > 1 => m,
      ScoringEngine() => 3,
      _ => 1,
    };

    final Widget input = engine.isFinished
        ? _ResultPanel(
            engine: engine,
            info: info,
            bestBefore: training.bestBefore(session.playerId, session.config),
            onUndo: training.undo,
            onAgain: () {
              training.finish();
              training.start(session.playerId, session.config);
            },
            onDone: () {
              training.finish();
              Navigator.of(context).pop();
            },
          )
        : TrainingPad(
            targets: engine.highlight,
            defaultMultiplier: defaultMultiplier,
            onThrow: training.throwDart,
            onUndo: training.canUndo ? training.undo : null,
          );

    final board = _TrainingBoard(engine: engine);

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        // Beendete Einheit beim Verlassen automatisch speichern.
        if (didPop && training.engine?.isFinished == true) training.finish();
      },
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: MediaQuery.sizeOf(context).height < 500 ? 48 : null,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(session.config.title),
              Text(state.nameOf(session.playerId),
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: BoardColors.metal)),
            ],
          ),
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(1),
            child: RingStripe(height: 1),
          ),
          actions: [
            IconButton(
              tooltip: 'Regeln',
              onPressed: () => showTrainingRules(context, info),
              icon: const Icon(Icons.info_outline),
            ),
            IconButton(
              tooltip: 'Rückgängig',
              onPressed: training.canUndo ? training.undo : null,
              icon: const Icon(Icons.undo),
            ),
          ],
        ),
        body: SafeArea(
          child: LayoutBuilder(builder: (context, constraints) {
            Widget sized(Widget child, {required double share}) =>
                engine.isFinished
                    ? child
                    : PadSize.fit(
                        width: constraints.maxWidth,
                        height: constraints.maxHeight,
                        rows: 6,
                        share: share,
                        child: child,
                      );
            if (constraints.sideBySide) {
              final wide = constraints.maxWidth >= 900;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                      flex: wide ? 3 : 5,
                      child: SingleChildScrollView(child: board)),
                  const VerticalDivider(width: 1),
                  Expanded(
                    flex: wide ? 2 : 4,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: SingleChildScrollView(
                            child: sized(input, share: 1)),
                      ),
                    ),
                  ),
                ],
              );
            }
            return Column(
              children: [
                Expanded(child: SingleChildScrollView(child: board)),
                const Divider(height: 1),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: sized(input, share: 0.58),
                  ),
                ),
              ],
            );
          }),
        ),
      ),
    );
  }
}

class _TrainingBoard extends StatelessWidget {
  final TrainingEngine engine;

  const _TrainingBoard({required this.engine});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final shownVisit = engine.visit.isNotEmpty ? engine.visit : engine.lastVisit;
    final faded = engine.visit.isEmpty;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: BoardColors.gold),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 20, 12),
              child: Row(
                children: [
                  Dartboard(size: 132, highlight: engine.highlight),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(engine.progress.toUpperCase(),
                            style: theme.textTheme.labelLarge?.copyWith(
                                color: BoardColors.metal, letterSpacing: 2)),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 300),
                          transitionBuilder: (child, anim) => ScaleTransition(
                            scale: CurvedAnimation(
                                parent: anim, curve: Curves.easeOutBack),
                            child: FadeTransition(opacity: anim, child: child),
                          ),
                          child: FittedBox(
                            key: ValueKey(engine.targetLabel),
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              engine.isFinished ? 'Fertig' : engine.targetLabel,
                              style: theme.textTheme.displayMedium?.copyWith(
                                fontSize: 64,
                                height: 1.05,
                                fontWeight: FontWeight.w800,
                                color: BoardColors.gold,
                              ),
                            ),
                          ),
                        ),
                        if (engine.targetHint != null && !engine.isFinished)
                          Text(engine.targetHint!,
                              style: theme.textTheme.bodyMedium
                                  ?.copyWith(color: BoardColors.cream)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (var i = 0; i < 3; i++)
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: BoardColors.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: BoardColors.line),
                    ),
                    child: Text(
                      i < shownVisit.length ? shownVisit[i].label : '·',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontFamily: BoardColors.numberFont,
                        color: faded ? BoardColors.metal : BoardColors.cream,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (engine.message != null) ...[
            const SizedBox(height: 8),
            Center(
              child: Text(engine.message!,
                  style: theme.textTheme.titleMedium
                      ?.copyWith(color: BoardColors.gold)),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              for (final s in engine.stats) _StatChip(label: s.$1, value: s.$2),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final String label;
  final String value;

  const _StatChip({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: BoardColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: BoardColors.line),
      ),
      child: Column(
        children: [
          Text(label,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: BoardColors.metal)),
          Text(value,
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontFamily: BoardColors.numberFont)),
        ],
      ),
    );
  }
}

class _ResultPanel extends StatelessWidget {
  final TrainingEngine engine;
  final TrainingInfo info;
  final int? bestBefore;
  final VoidCallback onUndo;
  final VoidCallback onAgain;
  final VoidCallback onDone;

  const _ResultPanel({
    required this.engine,
    required this.info,
    required this.bestBefore,
    required this.onUndo,
    required this.onAgain,
    required this.onDone,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final best = bestBefore;
    final isNewBest = best == null || info.isBetter(engine.score, best);
    final failed = engine is Bobs27Engine && (engine as Bobs27Engine).busted;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(failed ? 'Unter null – Spiel vorbei' : 'Geschafft!',
              style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text('${engine.score} ${info.unit}',
              style: theme.textTheme.displayMedium?.copyWith(
                  fontSize: 48, color: BoardColors.gold)),
          if (isNewBest && best != null)
            Text('Neuer Bestwert! (vorher $best)',
                style: theme.textTheme.titleMedium
                    ?.copyWith(color: BoardColors.gold))
          else if (best != null)
            Text('Bestwert: $best ${info.unit}',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: BoardColors.metal)),
          const SizedBox(height: 16),
          Row(
            children: [
              TextButton.icon(
                onPressed: onUndo,
                icon: const Icon(Icons.undo),
                label: const Text('Zurück'),
              ),
              const Spacer(),
              OutlinedButton(onPressed: onDone, child: const Text('Fertig')),
              const SizedBox(width: 8),
              FilledButton(onPressed: onAgain, child: const Text('Nochmal')),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> showTrainingRules(BuildContext context, TrainingInfo info) =>
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(info.name),
        content: Text(info.rules),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
        ],
      ),
    );
