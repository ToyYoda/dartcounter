import 'package:flutter/material.dart';

import '../domain/custom_rules.dart';
import '../online/ai_rules.dart';
import 'app_scope.dart';
import 'game_screen.dart' show RulesView;
import 'mode_sharing.dart';

/// Ergebnis des Erstellens: die Regeln und, falls gespeichert, die ID.
class CustomModeResult {
  final CustomRules rules;
  final String? savedId;
  const CustomModeResult(this.rules, this.savedId);
}

/// Spielmodus frei beschreiben, von der KI in Regeln übersetzen lassen,
/// prüfen, anpassen und speichern oder einmalig spielen.
class CustomModeScreen extends StatefulWidget {
  /// Zum Ändern: bestehende Regeln, ihre Beschreibung und ggf. die ID des
  /// gespeicherten Modus.
  final CustomRules? initialRules;
  final String? initialPrompt;
  final String? savedId;
  final List<String> initialTags;

  const CustomModeScreen(
      {super.key,
      this.initialRules,
      this.initialPrompt,
      this.savedId,
      this.initialTags = const []});

  bool get isEdit => initialRules != null;

  @override
  State<CustomModeScreen> createState() => _CustomModeScreenState();
}

class _CustomModeScreenState extends State<CustomModeScreen> {
  final _description = TextEditingController();
  final _feedback = TextEditingController();
  CustomRules? _rules;
  late List<String> _tags = List.of(widget.initialTags);
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _rules = widget.initialRules;
    _description.text = widget.initialPrompt?.trim().isNotEmpty == true
        ? widget.initialPrompt!
        : widget.initialRules?.description ?? '';
  }

  static const _examples = [
    'Wer zuerst eine Aufnahme mit einer Triple 17 und mindestens 80 Punkten wirft, gewinnt.',
    'Around the Clock: 1 bis 20 der Reihe nach, Doppel zählt zwei Felder weiter.',
    'Jeder hat 3 Leben. Wer in einer Aufnahme unter 40 bleibt, verliert eins.',
    'Nur Bulls zählen: 25 gibt 1 Punkt, Bull 2. Wer zuerst 10 Punkte hat, gewinnt.',
  ];

  @override
  void dispose() {
    _description.dispose();
    _feedback.dispose();
    super.dispose();
  }

  Future<void> _generate({bool refine = false}) async {
    final text = _description.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'Beschreibe zuerst deinen Spielmodus.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final rules = await generateRules(
        text,
        previous: refine ? _rules : null,
        feedback: refine ? _feedback.text : null,
      );
      if (!mounted) return;
      setState(() {
        _rules = rules;
        _feedback.clear();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e is AiRulesException
          ? e.message
          : 'Das hat nicht geklappt ($e). Bitte erneut versuchen.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _finish({required bool save}) {
    final rules = _rules!;
    final state = AppScope.read(context);
    final prompt = _description.text.trim();
    String? id;
    if (save) {
      if (widget.savedId != null) {
        state.updateCustomMode(widget.savedId!, rules, prompt);
        state.setCustomModeTags(widget.savedId!, _tags);
        id = widget.savedId;
      } else {
        id = state.saveCustomMode(rules, prompt, tags: _tags).id;
      }
    }
    Navigator.of(context).pop(CustomModeResult(rules, id));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rules = _rules;

    return Scaffold(
      appBar: AppBar(
          title: Text(widget.isEdit ? 'Regeln ändern' : 'Eigener Modus')),
      bottomNavigationBar: rules == null || _busy
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _finish(save: false),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(widget.savedId != null
                              ? 'Nur diesmal'
                              : 'Einmal spielen'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => _finish(save: true),
                        icon: const Icon(Icons.bookmark_add_outlined),
                        label: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(widget.savedId != null
                              ? 'Änderung speichern'
                              : 'Speichern'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('Beschreibe den Spielmodus so, wie du ihn einem Mitspieler erklären würdest.',
                  style: theme.textTheme.bodyMedium),
              const SizedBox(height: 12),
              TextField(
                controller: _description,
                enabled: !_busy,
                minLines: 3,
                maxLines: 8,
                maxLength: 1500,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: 'z. B. Wer zuerst eine Aufnahme mit einer Triple 17 '
                      'und mindestens 80 Punkten wirft, gewinnt.',
                ),
              ),
              if (rules == null) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final e in _examples)
                      ActionChip(
                        label: Text(e.length > 40 ? '${e.substring(0, 38)}…' : e),
                        onPressed: _busy
                            ? null
                            : () => setState(() => _description.text = e),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _busy ? null : _generate,
                  icon: const Icon(Icons.auto_awesome),
                  label: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('Regeln erstellen'),
                  ),
                ),
              ],
              if (_busy)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Column(
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 12),
                      Text('Die KI übersetzt deine Beschreibung in Regeln …'),
                    ],
                  ),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(_error!,
                      style: TextStyle(color: theme.colorScheme.error)),
                ),
              if (rules != null && !_busy) ...[
                const SizedBox(height: 8),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(rules.name, style: theme.textTheme.titleLarge),
                        const SizedBox(height: 8),
                        RulesView(rules: rules),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _tags.isEmpty
                          ? Text('Keine Tags', style: theme.textTheme.bodySmall)
                          : TagChips(tags: _tags),
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.sell_outlined, size: 18),
                      label: const Text('Tags'),
                      onPressed: () async {
                        final tags = await showTagEditor(context, _tags);
                        if (tags != null && mounted) {
                          setState(() => _tags = tags);
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text('Passt etwas nicht?', style: theme.textTheme.titleSmall),
                const SizedBox(height: 8),
                TextField(
                  controller: _feedback,
                  minLines: 1,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    hintText: 'z. B. Bull soll doppelt zählen',
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _generate(refine: true),
                        icon: const Icon(Icons.edit_note),
                        label: const Text('Anpassen'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _generate(),
                        icon: const Icon(Icons.refresh),
                        label: const Text('Neu erstellen'),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
