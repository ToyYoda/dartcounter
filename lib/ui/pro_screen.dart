import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../pro/pro_match.dart';
import 'app_scope.dart';
import 'game_screen.dart';
import 'pro_edit_screen.dart';
import 'theme.dart';

/// "Spiel gegen Profi": Liste der Profi-Spiele, Suche, Import.
class ProScreen extends StatefulWidget {
  const ProScreen({super.key});

  @override
  State<ProScreen> createState() => _ProScreenState();
}

class _ProScreenState extends State<ProScreen> {
  String _query = '';

  bool _matches(ProMatch m) {
    if (_query.isEmpty) return true;
    final hay = '${m.title} ${m.subtitle}'.toLowerCase();
    return _query
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .every(hay.contains);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final all = state.proMatches;
    final shown = all.where(_matches).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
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
          PopupMenuButton<String>(
            tooltip: 'Importieren',
            icon: const Icon(Icons.file_download),
            onSelected: (v) =>
                v == 'file' ? _importFile(context) : _importText(context),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'file', child: Text('JSON-Datei öffnen')),
              PopupMenuItem(value: 'text', child: Text('JSON einfügen')),
            ],
          ),
        ],
      ),
      body: all.isEmpty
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
                      'aus einer TV-Übertragung) oder importiere eine '
                      'JSON-Datei. Du spielst dann an Stelle eines Spielers; '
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
                          onPressed: () => _importFile(context),
                          icon: const Icon(Icons.file_open),
                          label: const Text('JSON-Datei öffnen'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                  child: TextField(
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: 'Spieler, Turnier, Jahr … '
                          '(${all.length} Spiele)',
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _query = v.trim()),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: shown.length,
                    itemBuilder: (context, i) {
                      final m = shown[i];
                      return Card(
                        child: ListTile(
                          title: Text(m.title),
                          subtitle: Text(
                              '${m.subtitle}\n${m.legScore[0]}:${m.legScore[1]} Legs'
                              ' · Ø ${m.averageOf(0).toStringAsFixed(1)} / '
                              '${m.averageOf(1).toStringAsFixed(1)}'),
                          isThreeLine: true,
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                  builder: (_) => ProMatchScreen(match: m))),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }

  Future<void> _importFile(BuildContext context) async {
    final file = await FilePicker.pickFile();
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!context.mounted) return;
    _importJson(context, utf8.decode(bytes, allowMalformed: true));
  }

  Future<void> _importText(BuildContext context) async {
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
    _importJson(context, text);
  }

  /// Übernimmt alle gültigen Spiele; ungültige werden übersprungen.
  void _importJson(BuildContext context, String text) {
    String message;
    try {
      final parsed = ProMatch.listFromJson(jsonDecode(text));
      final ok = <ProMatch>[];
      String? firstError;
      for (final raw in parsed) {
        final m = raw.normalized();
        final error = m.validate();
        if (error == null) {
          ok.add(m);
        } else {
          firstError ??= '${m.title}: $error';
        }
      }
      if (ok.isNotEmpty) AppScope.read(context).importProMatches(ok);
      final skipped = parsed.length - ok.length;
      message = ok.length == 1
          ? '1 Spiel importiert.'
          : '${ok.length} Spiele importiert.';
      if (skipped > 0) {
        message += ' $skipped übersprungen ($firstError).';
      }
    } on FormatException catch (e) {
      message = 'Import fehlgeschlagen: ${e.message}';
    } catch (e) {
      message = 'Import fehlgeschlagen: $e';
    }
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
          RadioGroup<int>(
            groupValue: _leg ?? -1,
            onChanged: (v) =>
                setState(() => _leg = (v == null || v < 0) ? null : v),
            child: Column(
              children: [
                RadioListTile<int>(
                  value: -1,
                  title: Text('Ganzes Spiel (First to ${m.legsToWin} Legs)'),
                  subtitle: Text('Original: ${m.legScore[0]}:${m.legScore[1]} Legs'),
                ),
                for (var i = 0; i < m.legs.length; i++)
                  RadioListTile<int>(
                    value: i,
                    title: Text('Nur Leg ${i + 1}'),
                    subtitle: Text(_legSummary(m, i)),
                  ),
              ],
            ),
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
