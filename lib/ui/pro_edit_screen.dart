import 'package:flutter/material.dart';

import '../data/app_state.dart';
import '../pro/pro_match.dart';
import 'app_scope.dart';
import 'theme.dart';

/// Profi-Spiel selbst erfassen oder bearbeiten (z. B. aus einer
/// TV-Übertragung abgetippt).
///
/// Je Leg werden die Aufnahmen beider Spieler als Zahlenfolge eingegeben
/// ("100 140 85 …", Bust = 0). Der Gewinner ergibt sich daraus, wer auf 0
/// kommt.
class ProEditScreen extends StatefulWidget {
  final ProMatch? match;

  const ProEditScreen({super.key, this.match});

  @override
  State<ProEditScreen> createState() => _ProEditScreenState();
}

class _LegInput {
  int starter;
  int checkoutDarts;
  final TextEditingController a;
  final TextEditingController b;

  _LegInput({this.starter = 0, this.checkoutDarts = 3, String a = '', String b = ''})
      : a = TextEditingController(text: a),
        b = TextEditingController(text: b);

  void dispose() {
    a.dispose();
    b.dispose();
  }
}

class _ProEditScreenState extends State<ProEditScreen> {
  final _event = TextEditingController();
  final _round = TextEditingController();
  final _date = TextEditingController();
  final _source = TextEditingController(text: 'TV-Übertragung, selbst erfasst');
  final _names = [TextEditingController(), TextEditingController()];
  final _avgs = [TextEditingController(), TextEditingController()];
  int _startScore = 501;
  int _legsToWin = 1;
  final List<_LegInput> _legs = [];

  @override
  void initState() {
    super.initState();
    final m = widget.match;
    if (m == null) {
      _legs.add(_LegInput());
      return;
    }
    _event.text = m.event;
    _round.text = m.round;
    _date.text = m.date;
    _source.text = m.source;
    _startScore = m.startScore;
    _legsToWin = m.legsToWin;
    for (var i = 0; i < 2; i++) {
      _names[i].text = m.players[i].name;
      final avg = m.players[i].average;
      if (avg != null) _avgs[i].text = avg.toString();
    }
    for (final l in m.legs) {
      _legs.add(_LegInput(
        starter: l.starter,
        checkoutDarts: l.checkoutDarts,
        a: l.visits[0].join(' '),
        b: l.visits[1].join(' '),
      ));
    }
  }

  @override
  void dispose() {
    for (final c in [_event, _round, _date, _source, ..._names, ..._avgs]) {
      c.dispose();
    }
    for (final l in _legs) {
      l.dispose();
    }
    super.dispose();
  }

  static List<int>? _parseVisits(String text) {
    final parts = text.split(RegExp(r'[\s,;]+')).where((s) => s.isNotEmpty);
    final result = <int>[];
    for (final p in parts) {
      final n = int.tryParse(p);
      if (n == null) return null;
      result.add(n);
    }
    return result;
  }

  String _name(int i) =>
      _names[i].text.trim().isEmpty ? 'Spieler ${i + 1}' : _names[i].text.trim();

  /// Rest nach allen Aufnahmen (oder null bei Eingabefehler).
  int? _rest(String text) {
    final v = _parseVisits(text);
    if (v == null) return null;
    return _startScore - v.fold(0, (a, b) => a + b);
  }

  /// Baut das Spiel aus den Eingaben; wirft FormatException bei Fehlern.
  ProMatch _build() {
    final legs = <ProLeg>[];
    for (var i = 0; i < _legs.length; i++) {
      final l = _legs[i];
      final a = _parseVisits(l.a.text);
      final b = _parseVisits(l.b.text);
      if (a == null || b == null) {
        throw FormatException('Leg ${i + 1}: nur Zahlen eingeben.');
      }
      if (a.isEmpty && b.isEmpty) continue;
      final restA = _startScore - a.fold(0, (x, y) => x + y);
      final restB = _startScore - b.fold(0, (x, y) => x + y);
      final winner = restA == 0 ? 0 : (restB == 0 ? 1 : -1);
      if (winner < 0) {
        throw FormatException('Leg ${i + 1}: niemand hat ausgecheckt '
            '(Rest ${_name(0)} $restA, ${_name(1)} $restB).');
      }
      legs.add(ProLeg(
          starter: l.starter,
          winner: winner,
          checkoutDarts: l.checkoutDarts,
          visits: [a, b]));
    }
    final players = [
      for (var i = 0; i < 2; i++)
        ProPlayer(
          name: _name(i),
          average: double.tryParse(_avgs[i].text.replaceAll(',', '.')),
        )
    ];
    final m = ProMatch(
      id: widget.match?.id ?? newId(),
      event: _event.text.trim().isEmpty ? 'Profi-Spiel' : _event.text.trim(),
      round: _round.text.trim(),
      date: _date.text.trim(),
      startScore: _startScore,
      legsToWin: _legsToWin,
      players: players,
      legs: legs,
      source: _source.text.trim(),
    );
    final error = m.validate();
    if (error != null) throw FormatException(error);
    return m;
  }

  void _save() {
    try {
      final m = _build();
      AppScope.read(context).importProMatches([m]);
      Navigator.pop(context, m);
    } on FormatException catch (e) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    InputDecoration deco(String label, {String? hint}) => InputDecoration(
        labelText: label, hintText: hint, border: const OutlineInputBorder());
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.match == null ? 'Profi-Spiel erfassen' : 'Bearbeiten'),
        actions: [
          TextButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.check),
              label: const Text('Speichern')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
              controller: _event,
              decoration: deco('Turnier', hint: 'z. B. PDC World Championship 2025')),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: TextField(controller: _round, decoration: deco('Runde'))),
            const SizedBox(width: 8),
            Expanded(
                child: TextField(
                    controller: _date, decoration: deco('Datum', hint: 'JJJJ-MM-TT'))),
          ]),
          const SizedBox(height: 8),
          TextField(controller: _source, decoration: deco('Quelle')),
          const SizedBox(height: 16),
          for (var i = 0; i < 2; i++) ...[
            Row(children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _names[i],
                  decoration: deco('Spieler ${i + 1}'),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _avgs[i],
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: deco('Ø (opt.)'),
                ),
              ),
            ]),
            const SizedBox(height: 8),
          ],
          Row(children: [
            const Text('Start'),
            const SizedBox(width: 8),
            DropdownButton<int>(
              value: _startScore,
              items: const [
                DropdownMenuItem(value: 501, child: Text('501')),
                DropdownMenuItem(value: 301, child: Text('301')),
              ],
              onChanged: (v) => setState(() => _startScore = v ?? 501),
            ),
            const SizedBox(width: 24),
            const Text('First to'),
            const SizedBox(width: 8),
            DropdownButton<int>(
              value: _legsToWin,
              items: [
                for (var n = 1; n <= 21; n++)
                  DropdownMenuItem(value: n, child: Text('$n')),
              ],
              onChanged: (v) => setState(() => _legsToWin = v ?? 1),
            ),
          ]),
          const SizedBox(height: 8),
          Text(
            'Aufnahmen je Leg mit Leerzeichen trennen, Bust als 0. '
            'Wer auf 0 kommt, hat das Leg gewonnen.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < _legs.length; i++) _legCard(i),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => setState(() => _legs.add(_LegInput(
                starter: _legs.isEmpty ? 0 : 1 - _legs.last.starter))),
            icon: const Icon(Icons.add),
            label: const Text('Leg hinzufügen'),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _legCard(int i) {
    final l = _legs[i];
    final theme = Theme.of(context);
    Widget visitsField(int p, TextEditingController c) {
      final rest = _rest(c.text);
      return TextField(
        controller: c,
        keyboardType: TextInputType.text,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: _name(p),
          hintText: '100 140 85 …',
          border: const OutlineInputBorder(),
          suffixText: rest == null
              ? '?'
              : rest == 0
                  ? 'Check'
                  : 'Rest $rest',
          suffixStyle: TextStyle(
              color: rest == null || rest < 0
                  ? BoardColors.red
                  : rest == 0
                      ? BoardColors.gold
                      : null),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Text('Leg ${i + 1}', style: theme.textTheme.titleMedium),
              const Spacer(),
              IconButton(
                tooltip: 'Leg entfernen',
                icon: const Icon(Icons.delete_outline),
                onPressed: _legs.length <= 1
                    ? null
                    : () => setState(() => _legs.removeAt(i).dispose()),
              ),
            ]),
            Wrap(
              spacing: 16,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(mainAxisSize: MainAxisSize.min, children: [
                  const Text('Anwurf '),
                  DropdownButton<int>(
                    value: l.starter,
                    items: [
                      for (var p = 0; p < 2; p++)
                        DropdownMenuItem(value: p, child: Text(_name(p))),
                    ],
                    onChanged: (v) => setState(() => l.starter = v ?? 0),
                  ),
                ]),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  const Text('Checkout mit '),
                  DropdownButton<int>(
                    value: l.checkoutDarts,
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('1 Dart')),
                      DropdownMenuItem(value: 2, child: Text('2 Darts')),
                      DropdownMenuItem(value: 3, child: Text('3 Darts')),
                    ],
                    onChanged: (v) => setState(() => l.checkoutDarts = v ?? 3),
                  ),
                ]),
              ],
            ),
            const SizedBox(height: 8),
            visitsField(0, l.a),
            const SizedBox(height: 8),
            visitsField(1, l.b),
          ],
        ),
      ),
    );
  }
}
