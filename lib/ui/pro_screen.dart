import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../pro/pro_match.dart';
import 'app_scope.dart';
import 'game_screen.dart';
import 'pro_edit_screen.dart';
import 'theme.dart';

/// "Spiel gegen Profi": Liste der Profi-Spiele, Import.
class ProScreen extends StatelessWidget {
  const ProScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final matches = state.proMatches;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gegen Profi'),
        actions: [
          IconButton(
            tooltip: 'Spiel erfassen',
            icon: const Icon(Icons.edit_note),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const ProEditScreen())),
          ),
          IconButton(
            tooltip: 'Spiele importieren (JSON)',
            icon: const Icon(Icons.file_download),
            onPressed: () => _import(context),
          ),
        ],
      ),
      body: matches.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.sports_esports,
                        size: 48, color: BoardColors.gold),
                    const SizedBox(height: 12),
                    Text('Noch keine Profi-Spiele',
                        style: theme.textTheme.titleLarge),
                    const SizedBox(height: 8),
                    const Text(
                      'Erfasse ein Profi-Spiel (Aufnahmen beider Spieler, z. B. '
                      'aus einer TV-Übertragung) oder importiere es als JSON. '
                      'Du spielst dann an Stelle eines Spielers; '
                      'dauert ein Leg länger als im Original, wirft der '
                      'Gegner simulierte Aufnahmen passend zu seinem Schnitt.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        FilledButton.icon(
                          onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                  builder: (_) => const ProEditScreen())),
                          icon: const Icon(Icons.edit_note),
                          label: const Text('Spiel erfassen'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _import(context),
                          icon: const Icon(Icons.file_download),
                          label: const Text('JSON importieren'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                for (final m in matches)
                  Card(
                    child: ListTile(
                      title: Text(m.title),
                      subtitle: Text(
                          '${m.subtitle}\n${m.legScore[0]}:${m.legScore[1]} Legs'
                          ' · Ø ${m.averageOf(0).toStringAsFixed(1)} / '
                          '${m.averageOf(1).toStringAsFixed(1)}'),
                      isThreeLine: true,
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => ProMatchScreen(match: m))),
                    ),
                  ),
              ],
            ),
    );
  }

  Future<void> _import(BuildContext context) async {
    final controller = TextEditingController();
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    if (clip?.text != null && clip!.text!.trimLeft().startsWith(RegExp(r'[\[{]'))) {
      controller.text = clip.text!;
    }
    if (!context.mounted) return;
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Profi-Spiele importieren'),
        content: SizedBox(
          width: 520,
          child: TextField(
            controller: controller,
            maxLines: 12,
            decoration: const InputDecoration(
              hintText: 'JSON hier einfügen (ein Spiel oder eine Liste)',
              border: OutlineInputBorder(),
            ),
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Abbrechen')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text),
              child: const Text('Importieren')),
        ],
      ),
    );
    if (text == null || text.trim().isEmpty || !context.mounted) return;
    String message;
    try {
      final matches = ProMatch.listFromJson(jsonDecode(text));
      for (final m in matches) {
        final error = m.validate();
        if (error != null) throw FormatException('${m.title}: $error');
      }
      final n = AppScope.read(context).importProMatches(matches);
      message = n == 1 ? '1 Spiel importiert.' : '$n Spiele importiert.';
    } on FormatException catch (e) {
      message = 'Import fehlgeschlagen: ${e.message}';
    } catch (e) {
      message = 'Import fehlgeschlagen: $e';
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

/// Ein Profi-Spiel: Rolle, eigenes Profil und Umfang wählen.
class ProMatchScreen extends StatefulWidget {
  final ProMatch match;

  const ProMatchScreen({super.key, required this.match});

  @override
  State<ProMatchScreen> createState() => _ProMatchScreenState();
}

class _ProMatchScreenState extends State<ProMatchScreen> {
  /// Rolle, die der Nutzer übernimmt (0/1); der andere ist der Gegner.
  int _role = 0;
  String? _playerId;

  /// null: ganzes Spiel, sonst Index des einzelnen Legs.
  int? _leg;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final m = widget.match;
    final players = state.activePlayers;
    _playerId ??= players.isNotEmpty ? players.first.id : null;
    final theme = Theme.of(context);
    final pro = 1 - _role;

    return Scaffold(
      appBar: AppBar(
        title: Text(m.title),
        actions: [
          IconButton(
            tooltip: 'Bearbeiten',
            icon: const Icon(Icons.edit),
            onPressed: () async {
              final edited = await Navigator.of(context).push<ProMatch>(
                  MaterialPageRoute(builder: (_) => ProEditScreen(match: m)));
              if (edited != null && context.mounted) {
                Navigator.of(context).pushReplacement(MaterialPageRoute(
                    builder: (_) => ProMatchScreen(match: edited)));
              }
            },
          ),
          IconButton(
            tooltip: 'Als JSON kopieren',
            icon: const Icon(Icons.copy),
            onPressed: () {
              Clipboard.setData(ClipboardData(
                  text: const JsonEncoder.withIndent('  ').convert(m.toJson())));
              ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('JSON kopiert.')));
            },
          ),
          IconButton(
            tooltip: 'Löschen',
            icon: const Icon(Icons.delete_outline),
            onPressed: () {
              state.deleteProMatch(m.id);
              Navigator.pop(context);
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(m.subtitle, style: theme.textTheme.bodyMedium),
          if (m.source.isNotEmpty)
            Text('Quelle: ${m.source}', style: theme.textTheme.bodySmall),
          const SizedBox(height: 16),
          Text('Du spielst als', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            segments: [
              for (var i = 0; i < 2; i++)
                ButtonSegment(value: i, label: Text(m.players[i].name)),
            ],
            selected: {_role},
            onSelectionChanged: (s) => setState(() => _role = s.first),
          ),
          const SizedBox(height: 8),
          Text(
              'Gegner: ${m.players[pro].name} '
              '(Ø ${m.averageOf(pro).toStringAsFixed(1)})',
              style: theme.textTheme.bodyMedium),
          const SizedBox(height: 20),
          Text('Dein Spielerprofil', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          if (players.isEmpty)
            const Text('Lege zuerst unter „Spieler“ ein Profil an.')
          else
            DropdownButton<String>(
              value: _playerId,
              isExpanded: true,
              items: [
                for (final p in players)
                  DropdownMenuItem(value: p.id, child: Text(p.name)),
              ],
              onChanged: (id) => setState(() => _playerId = id),
            ),
          const SizedBox(height: 20),
          Text('Was spielen?', style: theme.textTheme.titleMedium),
          RadioListTile<int?>(
            value: null,
            groupValue: _leg,
            onChanged: (v) => setState(() => _leg = v),
            title: Text('Ganzes Spiel (First to ${m.legsToWin})'),
            subtitle: Text('Original: ${m.legScore[0]}:${m.legScore[1]}'),
          ),
          for (var i = 0; i < m.legs.length; i++)
            RadioListTile<int?>(
              value: i,
              groupValue: _leg,
              onChanged: (v) => setState(() => _leg = v),
              title: Text('Nur Leg ${i + 1}'),
              subtitle: Text(_legSummary(m, i)),
            ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _playerId == null ? null : _start,
            icon: const Icon(Icons.play_arrow),
            label: Text('Gegen ${m.players[pro].name} spielen'),
          ),
        ],
      ),
    );
  }

  String _legSummary(ProMatch m, int i) {
    final l = m.legs[i];
    final w = m.players[l.winner].name;
    return '$w gewinnt mit ${l.dartsOf(l.winner)} Darts · '
        'Anwurf ${m.players[l.starter].name}';
  }

  void _start() {
    final state = AppScope.read(context);
    if (state.currentMatch != null) state.abortMatch();
    state.startProMatch(widget.match,
        proIndex: 1 - _role, playerId: _playerId!, singleLeg: _leg);
    Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const GameScreen()));
  }
}
