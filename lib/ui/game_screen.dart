import 'dart:convert';

import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../domain/checkout.dart';
import '../domain/cricket_engine.dart';
import '../domain/custom_engine.dart';
import '../domain/custom_rules.dart';
import '../domain/dart_throw.dart';
import '../domain/game_config.dart';
import '../domain/game_engine.dart';
import '../domain/match.dart';
import '../domain/match_engine.dart';
import '../domain/turn_history.dart';
import '../online/online_session.dart';
import 'app_scope.dart';
import 'custom_mode_screen.dart';
import 'dartboard.dart';
import 'online_video.dart';
import 'responsive.dart';
import 'theme.dart';

class GameScreen extends StatefulWidget {
  /// Gesetzt bei einem Online-Spiel.
  final OnlineSession? session;

  const GameScreen({super.key, this.session});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  int _multiplier = 1;

  void _throw(int segment) {
    final m = segment == 0 ? 1 : _multiplier;
    if (!DartThrow.isValid(segment, m)) return;
    AppScope.read(context).throwDart(DartThrow(segment, m));
    setState(() => _multiplier = 1);
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// Aufnahme als Summe eintragen. Liefert true, wenn eingetragen.
  Future<bool> _submitTurn(GameEngine engine, int score) async {
    final error = engine.validateTurnScore(score);
    if (error != null) {
      _snack(error);
      return false;
    }
    var darts = 3;
    if (engine.isCheckoutScore(score)) {
      final options = engine.possibleCheckoutDarts(score);
      if (options.length > 1) {
        final chosen = await showDialog<int>(
          context: context,
          builder: (ctx) => SimpleDialog(
            title: const Text('Mit wie vielen Darts ausgecheckt?'),
            children: [
              for (final n in options)
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(ctx, n),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(n == 1 ? '1 Dart' : '$n Darts',
                        style: const TextStyle(fontSize: 18)),
                  ),
                ),
            ],
          ),
        );
        if (chosen == null) return false;
        darts = chosen;
      } else if (options.length == 1) {
        darts = options.first;
      }
    }
    if (!mounted) return false;
    AppScope.read(context).enterTurn(score, darts: darts);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final engine = state.engine;
    final match = state.currentMatch;

    if (engine == null || match == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Kein laufendes Spiel.')),
      );
    }

    final x01 = engine is GameEngine ? engine : null;
    final cricket = engine is CricketEngine ? engine : null;
    final custom = engine is CustomEngine ? engine : null;
    final canUndo = state.canUndo;
    final session = widget.session;
    final perTurn =
        x01 != null && state.perTurnInput && engine.dartsInCurrentTurn == 0;

    Widget input;
    // Gerade nicht am Zug: der Eingabebereich zeigt den Spielverlauf und
    // bekommt dafür eine feste Höhe statt der Tasten.
    var waiting = false;
    // Tastenreihen des Eingabefelds (für die Tastengröße).
    var padRows = 0;
    double padExtra = 0;
    if (engine.isFinished) {
      input = _WinnerPanel(state: state, engine: engine);
    } else if (!state.canInput) {
      waiting = true;
      input = _WaitingPanel(
        state: state,
        engine: engine,
        onUndo: canUndo ? state.undo : null,
      );
    } else if (perTurn) {
      padRows = 4;
      padExtra = 150;
      input = _TurnPad(
        onSubmit: (score) => _submitTurn(x01, score),
        onUndo: canUndo ? state.undo : null,
      );
    } else {
      padRows = cricket != null ? 4 : 6;
      input = _DartPad(
        numbers: cricket != null
            ? cricket.targets.where((n) => n != 25).toList()
            : [for (var i = 1; i <= 20; i++) i],
        columns: cricket != null ? 3 : 5,
        multiplier: _multiplier,
        onMultiplier: (m) =>
            setState(() => _multiplier = _multiplier == m ? 1 : m),
        onThrow: _throw,
        onUndo: canUndo ? state.undo : null,
        targets: custom?.targetsOf(custom.currentPlayerId) ?? const {},
      );
    }

    final Widget scoreboard = cricket != null
        ? _CricketBoard(state: state, engine: cricket)
        : custom != null
            ? _CustomBoard(state: state, engine: custom)
            : _X01Scoreboard(state: state, engine: x01!);
    final Widget board = session == null
        ? scoreboard
        : Column(
            children: [
              // Video höchstens gut zwei Fünftel der Höhe, damit im
              // Querformat die Anzeige sichtbar bleibt.
              ConstrainedBox(
                constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.42),
                child: Center(child: OnlineVideoPanel(session: session)),
              ),
              if (session.error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                  child: Text(session.error!,
                      style: const TextStyle(color: BoardColors.red)),
                ),
              Expanded(child: scoreboard),
            ],
          );

    final shortScreen = MediaQuery.sizeOf(context).height < 500;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: shortScreen ? 44 : null,
        title: Text(match.config.description),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: RingStripe(height: 1),
        ),
        actions: [
          if (custom != null)
            IconButton(
              tooltip: 'Regeln',
              onPressed: () => showRulesDialog(context, custom.rules),
              icon: const Icon(Icons.info_outline),
            ),
          // Online: Modus des Gegners auf diesem Gerät übernehmen.
          if (custom != null &&
              state.isOnline &&
              !_hasExactMode(state, custom.rules))
            IconButton(
              tooltip: 'Modus speichern',
              onPressed: () {
                state.saveCustomMode(custom.rules, custom.rules.description);
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(SnackBar(
                      content: Text('„${custom.rules.name}“ gespeichert. '
                          'Du findest ihn unter „Eigener Modus“.')));
              },
              icon: const Icon(Icons.bookmark_add_outlined),
            ),
          if (x01 != null)
            IconButton(
              tooltip: state.perTurnInput
                  ? 'Eingabe pro Dart'
                  : 'Eingabe pro Aufnahme',
              onPressed: state.togglePerTurnInput,
              icon: Icon(state.perTurnInput ? Icons.adjust : Icons.dialpad),
            ),
          IconButton(
            tooltip: 'Rückgängig',
            onPressed: canUndo ? state.undo : null,
            icon: const Icon(Icons.undo),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            Widget sized(Widget child, {required double share}) => padRows == 0
                ? child
                : PadSize.fit(
                    width: constraints.maxWidth,
                    height: constraints.maxHeight,
                    rows: padRows,
                    share: share,
                    extra: padExtra,
                    child: child,
                  );
            if (constraints.sideBySide) {
              // Querformat: Anzeige links, Eingabe rechts.
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: constraints.maxWidth >= 900 ? 3 : 5, child: board),
                  const VerticalDivider(width: 1),
                  Expanded(
                    flex: constraints.maxWidth >= 900 ? 2 : 4,
                    child: waiting
                        ? input
                        : Center(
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
            // Hochformat: Anzeige oben, Eingabe unten. Das Tastenfeld nimmt
            // höchstens gut die Hälfte der Höhe, damit die Anzeige lesbar
            // bleibt (mit Video etwas weniger).
            return Column(
              children: [
                Expanded(child: board),
                const Divider(height: 1),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: waiting
                        // Gleich viel Platz wie sonst das Tastenfeld.
                        ? SizedBox(
                            height: constraints.maxHeight *
                                (session != null ? 0.40 : 0.45),
                            child: input,
                          )
                        : sized(input,
                            share: session != null ? 0.45 : 0.58),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- X01

class _X01Scoreboard extends StatelessWidget {
  final AppState state;
  final GameEngine engine;

  const _X01Scoreboard({required this.state, required this.engine});

  @override
  Widget build(BuildContext context) {
    final ids = engine.playerIds;
    return LayoutBuilder(builder: (context, c) {
      final scale = c.scale;
      // Ab Tablet-Breite und drei Spielern zwei Spalten.
      final columns = c.maxWidth >= 700 && ids.length >= 3 ? 2 : 1;
      final w = (c.maxWidth - 16) / columns;
      return SingleChildScrollView(
        padding: const EdgeInsets.all(8),
        child: Wrap(
          children: [
            for (final id in ids)
              SizedBox(
                width: w,
                child: _X01PlayerCard(
                    state: state, engine: engine, playerId: id, scale: scale),
              ),
          ],
        ),
      );
    });
  }
}

class _X01PlayerCard extends StatelessWidget {
  final AppState state;
  final GameEngine engine;
  final String playerId;
  final double scale;

  const _X01PlayerCard({
    required this.state,
    required this.engine,
    required this.playerId,
    this.scale = 1,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = engine.players[playerId]!;
    final active = !engine.isFinished && engine.currentPlayerId == playerId;
    final winner = engine.winnerId == playerId;
    final turn = active ? engine.currentTurn : null;
    final last = engine.lastCompletedTurnOf(playerId);

    String? hint;
    if (active && p.opened) {
      final route = Checkout.suggest(p.remaining,
          maxDarts: engine.dartsLeftInTurn,
          doubleOut: engine.config.doubleOut);
      if (route != null) hint = route.map((d) => d.label).join('  ');
    }

    final dartsText = turn == null
        ? null
        : [
            for (var i = 0; i < 3; i++)
              i < turn.darts.length ? turn.darts[i].label : '–'
          ].join('   ');

    String lastText = '';
    if (last != null) {
      lastText = '   Letzte: ${last.bust ? 'Bust' : last.scored}'
          '${last.simulated ? ' (sim.)' : ''}';
    }

    // Spiel gegen Profi: echte oder simulierte Würfe, Vergleich mit Original.
    final pro = state.proOpponent;
    final isPro = pro != null && pro.setup.proPlayerId == playerId;
    bool? proSimulated;
    String? proInfo;
    if (isPro) {
      proSimulated = pro.currentLegSimulated(engine);
      proInfo = proSimulated
          ? (pro.originalLeg(engine) == null
              ? 'Leg nicht im Original: simuliert (Ø ${pro.setup.proAverage.toStringAsFixed(1)})'
              : 'Leg dauert länger als im Original: simuliert '
                  '(Ø ${pro.setup.proAverage.toStringAsFixed(1)})')
          : 'Echte Würfe aus dem Original';
    } else if (pro != null) {
      final visits = engine.currentLeg.turns
          .where((t) => t.playerId == playerId && t.isComplete)
          .length;
      final name = pro.setup.roleName;
      if (pro.originalRoleCheckedOutBy(engine, visits)) {
        proInfo = 'Original: $name hatte hier ausgecheckt';
      } else {
        final rest = pro.originalRoleRemaining(engine, visits);
        if (rest != null) proInfo = 'Original: $name Rest $rest';
      }
    }

    return Card(
      color: winner
          ? const Color(0xFF2A2416)
          : active
              ? BoardColors.surfaceActive
              : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: active || winner ? BoardColors.gold : BoardColors.line,
          width: winner ? 2 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: _NameRow(
                            name: state.nameOf(playerId),
                            active: active,
                            winner: winner),
                      ),
                      if (proSimulated != null) ...[
                        const SizedBox(width: 8),
                        _ProDataChip(simulated: proSimulated),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  if (proInfo != null)
                    Text(proInfo,
                        style: theme.textTheme.bodySmall?.copyWith(
                            color: proSimulated == true
                                ? _ProDataChip.simColor
                                : BoardColors.creamDim)),
                  Text(
                    'Ø ${engine.averageOf(playerId).toStringAsFixed(1)}'
                    '   Darts ${engine.dartsThrownBy(playerId)}'
                    '${engine.config.legsToWin > 1 ? '   Legs ${p.legsWon}' : ''}'
                    '$lastText',
                    style: theme.textTheme.bodyMedium,
                  ),
                  if (!p.opened)
                    Text('Noch kein Double-In',
                        style: theme.textTheme.bodySmall),
                  if (dartsText != null) ...[
                    const SizedBox(height: 6),
                    Text(dartsText, style: theme.textTheme.titleMedium),
                  ],
                  if (hint != null) ...[
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: BoardColors.gold,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text('Finish: $hint',
                          style: theme.textTheme.bodyMedium?.copyWith(
                              color: BoardColors.black,
                              fontWeight: FontWeight.w700)),
                    ),
                  ],
                ],
              ),
            ),
            Text(
              '${p.remaining}',
              style: theme.textTheme.displayMedium?.copyWith(
                fontWeight: FontWeight.w800,
                fontSize: (active ? 60 : 44) * scale,
                height: 1,
                color: active ? BoardColors.gold : BoardColors.cream,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kennzeichnet, ob der Profi gerade echte oder simulierte Würfe spielt.
class _ProDataChip extends StatelessWidget {
  final bool simulated;

  const _ProDataChip({required this.simulated});

  static const Color simColor = Color(0xFFE08A3C);
  static const Color realColor = Color(0xFF6DB37A);

  @override
  Widget build(BuildContext context) {
    final color = simulated ? simColor : realColor;
    return Tooltip(
      message: simulated
          ? 'Ab hier gibt es keine echten Würfe mehr: der Profi spielt mit '
              'simulierten Aufnahmen passend zu seinem Schnitt.'
          : 'Die Aufnahmen stammen aus dem Original-Spiel.',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          border: Border.all(color: color),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(simulated ? Icons.auto_fix_high : Icons.verified,
                size: 14, color: color),
            const SizedBox(width: 4),
            Text(simulated ? 'SIMULIERT' : 'ECHT',
                style: TextStyle(
                    color: color,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8)),
          ],
        ),
      ),
    );
  }
}

class _NameRow extends StatelessWidget {
  final String name;
  final bool active;
  final bool winner;

  const _NameRow(
      {required this.name, required this.active, required this.winner});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (active)
          const Padding(
            padding: EdgeInsets.only(right: 6),
            child: Icon(Icons.play_arrow, size: 20),
          ),
        if (winner)
          const Padding(
            padding: EdgeInsets.only(right: 6),
            child: Icon(Icons.emoji_events, size: 20),
          ),
        Flexible(
          child: Text(name,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleLarge),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- Cricket

class _CricketBoard extends StatelessWidget {
  final AppState state;
  final CricketEngine engine;

  const _CricketBoard({required this.state, required this.engine});

  static String markSymbol(int marks) {
    switch (marks) {
      case 0:
        return '';
      case 1:
        return '/';
      case 2:
        return '✕';
      default:
        return 'Ⓧ';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ids = engine.playerIds;
    final turn = engine.currentTurn;
    final cutThroat = engine.config.cricketScoring.name == 'cutThroat';
    final showPoints = engine.config.cricketScoring.name != 'noScore';

    return LayoutBuilder(builder: (context, c) {
    // Zeilenhöhe so, dass die Tabelle möglichst ohne Scrollen passt.
    final rowCount = 1 +
        engine.targets.length +
        (showPoints ? 1 : 0) +
        (engine.config.legsToWin > 1 ? 1 : 0) +
        1;
    final scale = c.scale;
    final rowH = ((c.maxHeight - 16 - (turn != null ? 48 : 0)) / rowCount)
        .clamp(30.0, 44.0 * scale)
        .toDouble();

    Widget cell(Widget child, {Color? color}) => Container(
          color: color,
          height: rowH,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: child,
        );

    final big = theme.textTheme.titleLarge?.copyWith(
        fontSize: (theme.textTheme.titleLarge?.fontSize ?? 22) *
            (rowH < 38 ? 0.85 : scale));

    return ListView(
      padding: const EdgeInsets.all(8),
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(
                minWidth: c.maxWidth - 16),
            child: Table(
              defaultColumnWidth: const IntrinsicColumnWidth(),
              border: TableBorder.symmetric(
                  inside: BorderSide(color: theme.dividerColor)),
              children: [
                TableRow(children: [
                  cell(const SizedBox()),
                  for (final id in ids)
                    cell(
                      _NameRow(
                        name: state.nameOf(id),
                        active: !engine.isFinished &&
                            engine.currentPlayerId == id,
                        winner: engine.winnerId == id,
                      ),
                      color: !engine.isFinished &&
                              engine.currentPlayerId == id
                          ? BoardColors.surfaceActive
                          : null,
                    ),
                ]),
                for (final t in engine.targets)
                  TableRow(children: [
                    cell(
                      Text(t == 25 ? 'Bull' : '$t',
                          style: big?.copyWith(
                            color: engine.isOpenForSomeone(t)
                                ? null
                                : theme.disabledColor,
                          )),
                    ),
                    for (final id in ids)
                      cell(Text(
                          markSymbol(engine.players[id]!.marks[t]!),
                          style: big?.copyWith(
                              color: engine.players[id]!.marks[t]! >= 3
                                  ? BoardColors.green
                                  : BoardColors.cream))),
                  ]),
                if (showPoints)
                  TableRow(children: [
                    cell(Text(cutThroat ? 'Minus' : 'Punkte')),
                    for (final id in ids)
                      cell(Text('${engine.players[id]!.points}',
                          style: big?.copyWith(fontWeight: FontWeight.bold))),
                  ]),
                if (engine.config.legsToWin > 1)
                  TableRow(children: [
                    cell(const Text('Legs')),
                    for (final id in ids)
                      cell(Text('${engine.legsWonBy(id)}')),
                  ]),
                TableRow(children: [
                  cell(const Text('MPR')),
                  for (final id in ids)
                    cell(Text(engine.mprOf(id).toStringAsFixed(2))),
                ]),
              ],
            ),
          ),
        ),
        if (turn != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              '${state.nameOf(engine.currentPlayerId)}:   ${[
                for (var i = 0; i < 3; i++)
                  i < turn.darts.length ? turn.darts[i].label : '–'
              ].join('   ')}',
              style: theme.textTheme.titleMedium,
            ),
          ),
      ],
    );
    });
  }
}

// ---------------------------------------------------------------- Eigener Modus

/// Zeigt die Regeln eines eigenen Modus.
/// Ist genau dieser Modus (gleiche Regeln) schon gespeichert?
bool _hasExactMode(AppState state, CustomRules rules) {
  final raw = jsonEncode(rules.toJson());
  return state.customModes.any((m) => jsonEncode(m.rules.toJson()) == raw);
}

Future<void> showRulesDialog(BuildContext context, CustomRules rules) =>
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(rules.name),
        content: SingleChildScrollView(
          child: RulesView(rules: rules),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
        ],
      ),
    );

/// Regeln im Klartext plus aufklappbare technische Regeln.
class RulesView extends StatelessWidget {
  final CustomRules rules;

  const RulesView({super.key, required this.rules});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (rules.description.isNotEmpty)
          Text(rules.description, style: theme.textTheme.bodyLarge),
        Theme(
          data: theme.copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text('So rechnet die App', style: theme.textTheme.titleSmall),
            children: [
              for (final line in rules.technicalSummary)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(line, style: theme.textTheme.bodySmall),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CustomBoard extends StatelessWidget {
  final AppState state;
  final CustomEngine engine;

  const _CustomBoard({required this.state, required this.engine});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rules = engine.rules;
    final shown = rules.visibleVars;
    final turn = engine.currentTurn;
    final limit = rules.maxRounds;

    final targets = engine.isFinished
        ? const <int>{}
        : engine.targetsOf(engine.currentPlayerId);

    return ListView(
      padding: const EdgeInsets.all(8),
      children: [
        if (targets.isNotEmpty) _TargetPanel(targets: targets),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
          child: Text(
            'Runde ${engine.round}${limit != null ? ' von $limit' : ''}'
            '${engine.config.legsToWin > 1 ? '   ·   Leg ${engine.legIndex + 1}' : ''}',
            style: theme.textTheme.bodyMedium,
          ),
        ),
        for (final id in engine.playerIds)
          _customCard(context, id, shown, turn),
      ],
    );
  }

  Widget _customCard(BuildContext context, String id, List<String> shown,
      CustomTurn? turn) {
    final theme = Theme.of(context);
    final active = !engine.isFinished && engine.currentPlayerId == id;
    final winner = engine.winnerId == id;
    final out = engine.eliminated.contains(id);
    final values = engine.values[id]!;
    final last = engine.lastCompletedTurnOf(id);
    final main = shown.isEmpty ? null : shown.first;

    final dartsText = active && turn != null
        ? [
            for (var i = 0; i < engine.rules.dartsPerTurn; i++)
              i < turn.darts.length ? turn.darts[i].label : '–'
          ].join('   ')
        : null;

    final details = <String>[
      for (final v in shown.skip(1))
        '${engine.rules.labelOf(v)} ${formatRuleValue(values[v] ?? 0)}',
      if (engine.config.legsToWin > 1) 'Legs ${engine.legsWonBy(id)}',
      if (last != null)
        'Letzte: ${last.bust ? 'ungültig' : last.darts.map((d) => d.label).join(' ')}',
    ];

    return Opacity(
      opacity: out ? 0.45 : 1,
      child: Card(
        color: winner
            ? const Color(0xFF2A2416)
            : active
                ? BoardColors.surfaceActive
                : null,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: active || winner ? BoardColors.gold : BoardColors.line,
            width: winner ? 2 : 1,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _NameRow(
                        name: state.nameOf(id), active: active, winner: winner),
                    if (out)
                      Text('Ausgeschieden', style: theme.textTheme.bodySmall),
                    if (details.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(details.join('   '),
                          style: theme.textTheme.bodyMedium),
                    ],
                    if (dartsText != null) ...[
                      const SizedBox(height: 6),
                      Text(dartsText, style: theme.textTheme.titleMedium),
                    ],
                  ],
                ),
              ),
              if (main != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(engine.rules.labelOf(main),
                        style: theme.textTheme.bodySmall),
                    Text(
                      formatRuleValue(values[main] ?? 0),
                      style: theme.textTheme.displayMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontSize: active ? 52 : 40,
                        height: 1,
                        color: active ? BoardColors.gold : BoardColors.cream,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Aktuelles Ziel: Dartscheibe mit hervorgehobenem Feld und große Zahl.
class _TargetPanel extends StatelessWidget {
  final Set<int> targets;

  const _TargetPanel({required this.targets});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sorted = targets.toList()..sort();
    final label = sorted.map((t) => t == 25 ? 'Bull' : '$t').join(' · ');
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: BoardColors.gold),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 20, 12),
        child: Row(
          children: [
            Dartboard(size: 132, highlight: targets),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('ZIEL',
                      style: theme.textTheme.labelLarge?.copyWith(
                          color: BoardColors.metal, letterSpacing: 3)),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 350),
                    transitionBuilder: (child, anim) => ScaleTransition(
                      scale: CurvedAnimation(
                          parent: anim, curve: Curves.easeOutBack),
                      child: FadeTransition(opacity: anim, child: child),
                    ),
                    child: FittedBox(
                      key: ValueKey(label),
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        label,
                        style: theme.textTheme.displayMedium?.copyWith(
                          fontSize: 64,
                          height: 1.05,
                          fontWeight: FontWeight.w800,
                          color: BoardColors.gold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Eingabe

class _PadKey extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool highlighted;

  /// Akzentfarbe (Rahmen, bzw. Füllung wenn [highlighted]).
  final Color? color;

  /// Hintergrund im Normalzustand.
  final Color? fill;

  const _PadKey(this.label, this.onTap,
      {this.highlighted = false, this.color, this.fill});

  @override
  Widget build(BuildContext context) {
    final size = PadSize.of(context);
    final bg = highlighted ? (color ?? BoardColors.green) : (fill ?? BoardColors.surface);
    final fg = bg.computeLuminance() > 0.3 ? BoardColors.black : BoardColors.cream;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: SizedBox(
          height: size.keyHeight,
          child: TextButton(
            onPressed: onTap,
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              backgroundColor: bg,
              foregroundColor: fg,
              disabledForegroundColor: BoardColors.metalDark,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(
                  color: color ?? BoardColors.keyLine,
                  width: color != null ? 1.5 : 1,
                ),
              ),
            ),
            child: Text(label,
                style: TextStyle(
                    fontSize: size.fontSize, fontWeight: FontWeight.w700)),
          ),
        ),
      ),
    );
  }
}

/// Eingabe pro Dart.
class _DartPad extends StatelessWidget {
  final List<int> numbers;
  final int columns;
  final int multiplier;
  final ValueChanged<int> onMultiplier;
  final ValueChanged<int> onThrow;
  final VoidCallback? onUndo;

  /// Zielfelder (eigener Modus), deren Tasten golden leuchten.
  final Set<int> targets;

  const _DartPad({
    required this.numbers,
    required this.columns,
    required this.multiplier,
    required this.onMultiplier,
    required this.onThrow,
    required this.onUndo,
    this.targets = const {},
  });

  @override
  Widget build(BuildContext context) {
    String numLabel(int n) =>
        multiplier == 2 ? 'D$n' : multiplier == 3 ? 'T$n' : '$n';
    final rows = (numbers.length / columns).ceil();
    // Segmentfarben wie auf dem Board: 20 schwarz, 1 creme, 18 schwarz ...
    const boardOrder = [
      20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5
    ];
    Color? accentFor(int n) {
      final dark = boardOrder.indexOf(n).isEven;
      if (multiplier == 1) return null;
      return dark ? BoardColors.red : BoardColors.green;
    }
    Color fillFor(int n) => BoardColors.surface;

    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            _PadKey('Double', () => onMultiplier(2),
                highlighted: multiplier == 2,
                color: BoardColors.red),
            _PadKey('Triple', () => onMultiplier(3),
                highlighted: multiplier == 3,
                color: BoardColors.green),
          ]),
          for (var r = 0; r < rows; r++)
            Row(children: [
              for (var c = 0; c < columns; c++)
                if (r * columns + c < numbers.length)
                  _PadKey(numLabel(numbers[r * columns + c]),
                      () => onThrow(numbers[r * columns + c]),
                      highlighted: targets.contains(numbers[r * columns + c]),
                      color: targets.contains(numbers[r * columns + c])
                          ? BoardColors.gold
                          : accentFor(numbers[r * columns + c]),
                      fill: fillFor(numbers[r * columns + c]))
                else
                  const Expanded(child: SizedBox()),
            ]),
          Row(children: [
            _PadKey(multiplier == 2 ? 'Bull' : '25',
                multiplier == 3 ? null : () => onThrow(25),
                highlighted: targets.contains(25),
                color: targets.contains(25)
                    ? BoardColors.gold
                    : multiplier == 2
                        ? BoardColors.red
                        : BoardColors.green),
            _PadKey('Miss', () => onThrow(0), fill: BoardColors.blackSoft),
            _PadKey('↶', onUndo, color: BoardColors.metalDark),
          ]),
        ],
      ),
    );
  }
}

/// Eingabe einer ganzen Aufnahme als Summe.
class _TurnPad extends StatefulWidget {
  final Future<bool> Function(int score) onSubmit;
  final VoidCallback? onUndo;

  const _TurnPad({required this.onSubmit, required this.onUndo});

  @override
  State<_TurnPad> createState() => _TurnPadState();
}

class _TurnPadState extends State<_TurnPad> {
  String _value = '';

  void _digit(String d) {
    if (_value.length >= 3) return;
    setState(() => _value = _value == '0' ? d : _value + d);
  }

  Future<void> _submit([int? quick]) async {
    final score = quick ?? int.tryParse(_value) ?? 0;
    final ok = await widget.onSubmit(score);
    if (ok && mounted) setState(() => _value = '');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const quick = [26, 41, 45, 60, 81, 85, 100, 140, 180];
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 56,
            alignment: Alignment.center,
            child: Text(
              _value.isEmpty ? 'Punkte der Aufnahme' : _value,
              style: _value.isEmpty
                  ? theme.textTheme.titleMedium
                      ?.copyWith(color: theme.hintColor)
                  : theme.textTheme.headlineMedium,
            ),
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              for (final q in quick)
                ActionChip(label: Text('$q'), onPressed: () => _submit(q)),
            ],
          ),
          const SizedBox(height: 6),
          for (final row in const [
            ['1', '2', '3'],
            ['4', '5', '6'],
            ['7', '8', '9'],
          ])
            Row(children: [
              for (final d in row) _PadKey(d, () => _digit(d)),
            ]),
          Row(children: [
            _PadKey('⌫', () {
              if (_value.isNotEmpty) {
                setState(
                    () => _value = _value.substring(0, _value.length - 1));
              } else {
                widget.onUndo?.call();
              }
            }),
            _PadKey('0', () => _digit('0')),
            _PadKey('OK', () => _submit(),
                highlighted: true, color: BoardColors.gold),
          ]),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- Sieg

class _WinnerPanel extends StatelessWidget {
  final AppState state;
  final MatchEngine engine;

  const _WinnerPanel({required this.state, required this.engine});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final winnerId = engine.winnerId!;
    final match = state.currentMatch!;
    final e = engine;
    final detail = e is GameEngine
        ? 'Ø ${e.averageOf(winnerId).toStringAsFixed(1)} · '
            '${e.dartsThrownBy(winnerId)} Darts'
        : e is CricketEngine
            ? 'MPR ${e.mprOf(winnerId).toStringAsFixed(2)} · '
                '${e.dartsThrownBy(winnerId)} Darts'
            : e is CustomEngine
                ? '${e.dartsThrownBy(winnerId)} Darts'
                    '${e.decidedByLimit ? ' · nach ${e.rules.maxRounds} Runden' : ''}'
                : '';
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.emoji_events, size: 64, color: BoardColors.gold),
          const SizedBox(height: 8),
          Text('${state.nameOf(winnerId)} gewinnt!',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall),
          Text(detail, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          if (state.isOnline && state.onlineRematch == null)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text('Revanche startet der Ersteller des Raums.',
                  textAlign: TextAlign.center),
            )
          else
          FilledButton(
            onPressed: () {
              if (state.isOnline) {
                state.onlineRematch?.call();
                return;
              }
              final config =
                  match.config.copyWith(perTurnInput: state.perTurnInput);
              // Revanche: der bisherige Zweite beginnt.
              final order = [
                ...match.playerIds.skip(1),
                match.playerIds.first,
              ];
              state.finishMatch();
              state.startMatch(config, order);
            },
            child: const Text('Speichern & Revanche'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () {
              state.finishMatch();
              Navigator.of(context).pop();
            },
            child: const Text('Speichern & beenden'),
          ),
          if (match.config.isCustom &&
              match.config.customRules != null &&
              !state.isOnline) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.edit_note),
              label: const Text('Regeln ändern & Revanche'),
              onPressed: () => _editAndRematch(context, match),
            ),
          ],
          const SizedBox(height: 8),
          TextButton(
            onPressed: state.canUndo ? state.undo : null,
            child: const Text('Letzten Wurf rückgängig'),
          ),
        ],
      ),
    );
  }
}

/// Eigener Modus: Regeln nach dem Spiel ändern und mit den neuen Regeln
/// eine Revanche starten. Das beendete Spiel bleibt mit den alten Regeln
/// gespeichert.
Future<void> _editAndRematch(BuildContext context, Match match) async {
  final state = AppScope.read(context);
  final rules = match.config.customRules!;
  final saved = state.customModeFor(rules);
  final result = await Navigator.of(context).push<CustomModeResult>(
      MaterialPageRoute(
          builder: (_) => CustomModeScreen(
              initialRules: rules,
              initialPrompt: saved?.prompt,
              savedId: saved?.id)));
  if (result == null) return;
  final old = match.config;
  final config = GameConfig(
    mode: GameMode.custom,
    legsToWin: old.legsToWin,
    perTurnInput: state.perTurnInput,
    customRules: result.rules,
  );
  final order = [...match.playerIds.skip(1), match.playerIds.first];
  state.finishMatch();
  state.startMatch(config, order);
}

/// Online: Der Gegner ist am Zug.
/// Wird gezeigt, wenn auf diesem Gerät gerade niemand werfen darf (online
/// der Gegner, gegen den Profi dessen Aufnahme): statt der Tasten steht dort
/// der Spielverlauf, Aufnahme für Aufnahme, die neueste oben.
class _WaitingPanel extends StatelessWidget {
  final AppState state;
  final MatchEngine engine;
  final VoidCallback? onUndo;

  const _WaitingPanel(
      {required this.state, required this.engine, required this.onUndo});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = engine.currentPlayerId;
    final entries = turnHistoryOf(engine).reversed.toList();
    final multiLeg = entries.any((e) => e.legIndex > 0);

    final rows = <Widget>[];
    for (var i = 0; i < entries.length; i++) {
      final e = entries[i];
      if (multiLeg && (i == 0 || entries[i - 1].legIndex != e.legIndex)) {
        rows.add(_LegLabel(index: e.legIndex));
      }
      rows.add(_HistoryRow(
        entry: e,
        name: state.nameOf(e.playerId),
        atBoard: e.playerId == current,
      ));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
          child: Row(
            children: [
              const Icon(Icons.hourglass_top,
                  color: BoardColors.gold, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text('${state.nameOf(current)} ist am Board',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium),
              ),
              if (onUndo != null)
                TextButton.icon(
                  onPressed: onUndo,
                  icon: const Icon(Icons.undo, size: 18),
                  label: const Text('Mein Wurf'),
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: entries.isEmpty
              ? Center(
                  child: Text('Die Würfe erscheinen hier automatisch.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium),
                )
              : ListView(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  children: rows,
                ),
        ),
      ],
    );
  }
}

class _LegLabel extends StatelessWidget {
  final int index;

  const _LegLabel({required this.index});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Text('LEG ${index + 1}',
          style: const TextStyle(
              color: BoardColors.metal,
              fontSize: 11,
              letterSpacing: 1.5,
              fontWeight: FontWeight.w600)),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  final TurnHistoryEntry entry;
  final String name;
  final bool atBoard;

  const _HistoryRow(
      {required this.entry, required this.name, required this.atBoard});

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final String darts;
    if (e.enteredDarts != null) {
      darts = e.enteredDarts == 1 ? '1 Dart' : '${e.enteredDarts} Darts';
    } else {
      darts = [
        for (var i = 0; i < 3; i++)
          if (i < e.darts.length)
            e.darts[i].label
          else if (e.running)
            '–'
      ].join('   ');
    }
    final scoreColor = e.bust
        ? BoardColors.red
        : e.won
            ? BoardColors.gold
            : BoardColors.cream;

    return Container(
      color: e.running ? BoardColors.surfaceActive : null,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: atBoard ? BoardColors.gold : BoardColors.creamDim,
                    fontSize: 14)),
          ),
          Expanded(
            flex: 4,
            child: Text(darts + (e.simulated ? '  (sim.)' : ''),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: BoardColors.cream,
                    fontSize: 14,
                    fontFeatures: [FontFeature.tabularFigures()])),
          ),
          SizedBox(
            width: 64,
            child: Text(e.score,
                textAlign: TextAlign.right,
                style: TextStyle(
                    fontFamily: BoardColors.numberFont,
                    color: scoreColor,
                    fontSize: 20,
                    fontWeight: FontWeight.w600)),
          ),
          SizedBox(
            width: 84,
            child: Text(e.note ?? '',
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: BoardColors.creamDim, fontSize: 12)),
          ),
        ],
      ),
    );
  }
}
