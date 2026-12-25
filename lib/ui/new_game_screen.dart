import 'package:flutter/material.dart';

import '../domain/custom_rules.dart';
import '../domain/game_config.dart';
import 'app_scope.dart';
import 'custom_mode_screen.dart';
import 'game_screen.dart';
import 'mode_sharing.dart';
import 'public_modes_screen.dart';
import 'players_screen.dart';

class NewGameScreen extends StatefulWidget {
  const NewGameScreen({super.key});

  @override
  State<NewGameScreen> createState() => _NewGameScreenState();
}

class _NewGameScreenState extends State<NewGameScreen> {
  late GameMode _mode;
  late CricketScoring _cricketScoring;
  late bool _cricketRandom;
  late bool _perTurnInput;
  late int _startScore;
  late bool _doubleIn;
  late bool _doubleOut;
  late int _legsToWin;

  /// Eigener Modus: gewählte Regeln (gespeichert oder einmalig).
  CustomRules? _customRules;
  String? _customId;

  /// Ausgewählte Spieler in Wurfreihenfolge.
  final List<String> _selected = [];
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    final last = AppScope.read(context).lastConfig;
    _mode = last.mode;
    _cricketScoring = last.cricketScoring;
    _cricketRandom = last.cricketRandom;
    _perTurnInput = last.perTurnInput;
    _startScore = last.startScore;
    _doubleIn = last.doubleIn;
    _doubleOut = last.doubleOut;
    _legsToWin = last.legsToWin;
    _customRules = last.customRules;
    if (_mode == GameMode.custom && _customRules == null) _mode = GameMode.x01;
    _initialized = true;
  }

  void _toggle(String id) {
    setState(() {
      if (_selected.contains(id)) {
        _selected.remove(id);
      } else {
        _selected.add(id);
      }
    });
  }

  void _start() {
    final state = AppScope.read(context);
    if (state.currentMatch != null) state.abortMatch();
    state.startMatch(
      GameConfig(
        mode: _mode,
        cricketScoring: _cricketScoring,
        cricketRandom: _cricketRandom,
        perTurnInput: _perTurnInput,
        startScore: _startScore,
        doubleIn: _doubleIn,
        doubleOut: _doubleOut,
        legsToWin: _legsToWin,
        customRules: _mode == GameMode.custom ? _customRules : null,
      ),
      _selected,
    );
    Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const GameScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final players = state.activePlayers;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Neues Spiel')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            onPressed: _selected.isEmpty ||
                    (_mode == GameMode.custom && _customRules == null)
                ? null
                : _start,
            icon: const Icon(Icons.play_arrow),
            label: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(_selected.isEmpty
                  ? 'Spieler auswählen'
                  : 'Spiel starten (${_selected.length} Spieler)'),
            ),
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('Modus', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 301, label: Text('301')),
                  ButtonSegment(value: 501, label: Text('501')),
                  ButtonSegment(value: 0, label: Text('Cricket')),
                  ButtonSegment(value: -1, label: Text('Eigener')),
                ],
                selected: {
                  _mode == GameMode.cricket
                      ? 0
                      : _mode == GameMode.custom
                          ? -1
                          : _startScore
                },
                onSelectionChanged: (s) => setState(() {
                  if (s.first == 0) {
                    _mode = GameMode.cricket;
                  } else if (s.first == -1) {
                    _mode = GameMode.custom;
                  } else {
                    _mode = GameMode.x01;
                    _startScore = s.first;
                  }
                }),
              ),
              const SizedBox(height: 8),
              if (_mode == GameMode.custom) ...[
                _customSection(context),
              ] else if (_mode == GameMode.x01) ...[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Double-In'),
                  subtitle:
                      const Text('Punkte zählen erst ab dem ersten Doppel'),
                  value: _doubleIn,
                  onChanged: (v) => setState(() => _doubleIn = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Double-Out'),
                  subtitle: const Text('Das Spiel muss mit einem Doppel enden'),
                  value: _doubleOut,
                  onChanged: (v) => setState(() => _doubleOut = v),
                ),
                const SizedBox(height: 8),
                Text('Eingabe', style: theme.textTheme.titleSmall),
                const SizedBox(height: 8),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Pro Dart')),
                    ButtonSegment(value: true, label: Text('Pro Aufnahme')),
                  ],
                  selected: {_perTurnInput},
                  onSelectionChanged: (s) =>
                      setState(() => _perTurnInput = s.first),
                ),
                const SizedBox(height: 4),
                Text('Lässt sich im Spiel jederzeit umschalten.',
                    style: theme.textTheme.bodySmall),
              ] else ...[
                Text('Punkte', style: theme.textTheme.titleSmall),
                const SizedBox(height: 8),
                SegmentedButton<CricketScoring>(
                  segments: const [
                    ButtonSegment(
                        value: CricketScoring.standard, label: Text('Standard')),
                    ButtonSegment(
                        value: CricketScoring.cutThroat,
                        label: Text('Cut-Throat')),
                    ButtonSegment(
                        value: CricketScoring.noScore,
                        label: Text('Ohne Punkte')),
                  ],
                  selected: {_cricketScoring},
                  onSelectionChanged: (s) =>
                      setState(() => _cricketScoring = s.first),
                ),
                const SizedBox(height: 4),
                Text(
                  switch (_cricketScoring) {
                    CricketScoring.standard =>
                      'Treffer auf eigene geschlossene Zahlen geben dir Pluspunkte, solange ein Gegner sie noch offen hat. Wer alles zu hat und vorne liegt, gewinnt.',
                    CricketScoring.cutThroat =>
                      'Treffer auf eigene geschlossene Zahlen geben allen Gegnern Minuspunkte, die sie noch offen haben. Wer alles zu hat und die wenigsten Punkte hat, gewinnt.',
                    CricketScoring.noScore =>
                      'Keine Punkte: Wer zuerst alle Zahlen und Bull geschlossen hat, gewinnt.',
                  },
                  style: theme.textTheme.bodySmall,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Zufällige Zahlen'),
                  subtitle: const Text(
                      'Sechs ausgeloste Zahlen statt 15 bis 20, dazu Bull. Jedes Leg wird neu gelost.'),
                  value: _cricketRandom,
                  onChanged: (v) => setState(() => _cricketRandom = v),
                ),
              ],
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Legs zum Sieg'),
                subtitle: Text(_legsToWin == 1
                    ? 'Ein Leg entscheidet'
                    : 'First to $_legsToWin Legs'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      onPressed: _legsToWin > 1
                          ? () => setState(() => _legsToWin--)
                          : null,
                      icon: const Icon(Icons.remove),
                    ),
                    Text('$_legsToWin', style: theme.textTheme.titleMedium),
                    IconButton(
                      onPressed: _legsToWin < 11
                          ? () => setState(() => _legsToWin++)
                          : null,
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
              ),
              const Divider(height: 32),
              Row(
                children: [
                  Expanded(
                    child: Text('Spieler (Reihenfolge = Antippen)',
                        style: theme.textTheme.titleMedium),
                  ),
                  if (_selected.length > 1)
                    IconButton(
                      tooltip: 'Reihenfolge mischen',
                      onPressed: () => setState(() => _selected.shuffle()),
                      icon: const Icon(Icons.shuffle),
                    ),
                  IconButton(
                    tooltip: 'Spieler anlegen',
                    onPressed: () async {
                      final p = await addPlayerDialog(context);
                      if (p != null) setState(() => _selected.add(p.id));
                    },
                    icon: const Icon(Icons.person_add),
                  ),
                ],
              ),
              if (players.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text('Lege zuerst einen Spieler an (Symbol oben rechts).'),
                ),
              for (final p in players)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  onTap: () => _toggle(p.id),
                  leading: _selected.contains(p.id)
                      ? CircleAvatar(
                          backgroundColor: theme.colorScheme.primary,
                          foregroundColor: theme.colorScheme.onPrimary,
                          child: Text('${_selected.indexOf(p.id) + 1}'),
                        )
                      : const CircleAvatar(child: Icon(Icons.person_outline)),
                  title: Text(p.name),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _createCustom() async {
    final result = await Navigator.of(context).push<CustomModeResult>(
        MaterialPageRoute(builder: (_) => const CustomModeScreen()));
    if (result == null || !mounted) return;
    setState(() {
      _customRules = result.rules;
      _customId = result.savedId;
    });
  }

  Future<void> _editCustom(String id) async {
    final m = AppScope.read(context).customModes.firstWhere((m) => m.id == id);
    final result = await Navigator.of(context).push<CustomModeResult>(
        MaterialPageRoute(
            builder: (_) => CustomModeScreen(
                initialRules: m.rules,
                initialPrompt: m.prompt,
                initialTags: m.tags,
                savedId: m.id)));
    if (result == null || !mounted) return;
    setState(() {
      _customRules = result.rules;
      _customId = result.savedId;
    });
  }

  Future<void> _browsePublic() async {
    final id = await Navigator.of(context).push<String>(MaterialPageRoute(
        builder: (_) => const PublicModesScreen(pick: true)));
    if (id == null || !mounted) return;
    final m = AppScope.read(context).customModes.where((m) => m.id == id);
    if (m.isEmpty) return;
    setState(() {
      _customId = id;
      _customRules = m.first.rules;
    });
  }

  Future<void> _editTags(String id) async {
    final state = AppScope.read(context);
    final m = state.customModes.firstWhere((m) => m.id == id);
    final tags = await showTagEditor(context, m.tags);
    if (tags == null || !mounted) return;
    state.setCustomModeTags(id, tags);
  }

  Future<void> _renameCustom(String id, String current) async {
    final controller = TextEditingController(text: current);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Modus umbenennen'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 40,
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Abbrechen')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text),
              child: const Text('Speichern')),
        ],
      ),
    );
    if (name == null || name.trim().isEmpty || !mounted) return;
    final state = AppScope.read(context);
    state.renameCustomMode(id, name);
    if (_customId == id) {
      setState(() => _customRules =
          state.customModes.firstWhere((m) => m.id == id).rules);
    }
  }

  Future<void> _deleteCustom(String id, String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('„$name“ löschen?'),
        content: const Text('Bereits gespielte Spiele bleiben erhalten.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Abbrechen')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Löschen')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    AppScope.read(context).deleteCustomMode(id);
    if (_customId == id) {
      setState(() {
        _customId = null;
        _customRules = null;
      });
    }
  }

  Widget _customSection(BuildContext context) {
    final theme = Theme.of(context);
    final saved = AppScope.of(context).customModes;
    final selectedUnsaved = _customRules != null && _customId == null;
    // Gespeicherten Modus wiedererkennen, wenn er aus dem letzten Spiel kommt.
    String? selectedId = _customId;
    if (selectedId == null && _customRules != null) {
      for (final m in saved) {
        if (m.rules.name == _customRules!.name) selectedId = m.id;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Beschreibe einen Modus frei, die KI macht daraus Regeln. '
            'Gespielt wird danach ohne Internet.',
            style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        if (selectedUnsaved && selectedId == null)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.radio_button_checked),
            title: Text(_customRules!.name),
            subtitle: const Text('Nicht gespeichert'),
            trailing: IconButton(
              tooltip: 'Speichern',
              icon: const Icon(Icons.bookmark_add_outlined),
              onPressed: () {
                final m = AppScope.read(context).saveCustomMode(
                    _customRules!, _customRules!.description);
                setState(() => _customId = m.id);
              },
            ),
            onTap: () => showRulesDialog(context, _customRules!),
          ),
        for (final m in saved)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(selectedId == m.id
                ? Icons.radio_button_checked
                : Icons.radio_button_unchecked),
            title: Text(m.rules.name),
            subtitle: m.rules.description.isEmpty &&
                    m.tags.isEmpty &&
                    m.publicId == null
                ? null
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (m.rules.description.isNotEmpty)
                        Text(m.rules.description,
                            maxLines: 2, overflow: TextOverflow.ellipsis),
                      if (m.tags.isNotEmpty || m.publicId != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Row(
                            children: [
                              if (m.publicId != null)
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: Tooltip(
                                    message: 'Veröffentlicht',
                                    child: Icon(Icons.public,
                                        size: 16,
                                        color: theme.colorScheme.primary),
                                  ),
                                ),
                              Expanded(child: TagChips(tags: m.tags)),
                            ],
                          ),
                        ),
                    ],
                  ),
            onTap: () => setState(() {
              _customId = m.id;
              _customRules = m.rules;
            }),
            trailing: PopupMenuButton<String>(
              onSelected: (action) {
                switch (action) {
                  case 'rules':
                    showRulesDialog(context, m.rules);
                  case 'edit':
                    _editCustom(m.id);
                  case 'rename':
                    _renameCustom(m.id, m.rules.name);
                  case 'tags':
                    _editTags(m.id);
                  case 'publish':
                    publishCustomMode(context, m.id);
                  case 'unpublish':
                    unpublishCustomMode(context, m.publicId!, m.rules.name,
                        localId: m.id);
                  case 'delete':
                    _deleteCustom(m.id, m.rules.name);
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                    value: 'rules', child: Text('Regeln ansehen')),
                const PopupMenuItem(value: 'edit', child: Text('Regeln ändern')),
                const PopupMenuItem(value: 'rename', child: Text('Umbenennen')),
                const PopupMenuItem(
                    value: 'tags', child: Text('Tags bearbeiten')),
                PopupMenuItem(
                    value: 'publish',
                    child: Text(m.publicId == null
                        ? 'Veröffentlichen'
                        : 'Veröffentlichung aktualisieren')),
                if (m.publicId != null)
                  const PopupMenuItem(
                      value: 'unpublish',
                      child: Text('Veröffentlichung zurückziehen')),
                const PopupMenuItem(value: 'delete', child: Text('Löschen')),
              ],
            ),
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _createCustom,
          icon: const Icon(Icons.auto_awesome),
          label: const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Text('Neuen Modus beschreiben'),
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _browsePublic,
          icon: const Icon(Icons.public),
          label: const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Text('Öffentliche Modi entdecken'),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}
