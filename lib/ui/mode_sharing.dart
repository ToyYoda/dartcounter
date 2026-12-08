import 'package:flutter/material.dart';

import '../data/storage.dart';
import '../domain/rating.dart';
import '../online/catalog.dart';
import 'app_scope.dart';
import 'theme.dart';

/// Vorschläge im Tag-Dialog.
const tagSuggestions = [
  'Party',
  'Training',
  'Zufall',
  'Kurz',
  'Lang',
  'Anfänger',
  'Profi',
  '2 Spieler',
  'Mehrspieler',
  'Leben',
  'Doppel',
  'Bull',
];

/// Kleine Tag-Chips (nur Anzeige oder antippbar).
class TagChips extends StatelessWidget {
  final List<String> tags;
  final void Function(String tag)? onTap;
  final String? selected;

  const TagChips({super.key, required this.tags, this.onTap, this.selected});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final t in tags)
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap == null ? null : () => onTap!(t),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: selected?.toLowerCase() == t.toLowerCase()
                    ? theme.colorScheme.primary.withValues(alpha: 0.25)
                    : theme.colorScheme.surfaceContainerHighest,
                border: Border.all(
                    color: theme.colorScheme.primary.withValues(alpha: 0.35)),
              ),
              child: Text('#$t', style: theme.textTheme.labelSmall),
            ),
          ),
      ],
    );
  }
}

/// Bewertung als Zeile: „Sehr positiv · 92 % von 61“.
class RatingText extends StatelessWidget {
  final Rating rating;
  final TextStyle? style;

  const RatingText({super.key, required this.rating, this.style});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = switch (rating.tone) {
      1 => const Color(0xFF6CC28A),
      -1 => const Color(0xFFE0735B),
      _ => BoardColors.gold,
    };
    final base = style ?? theme.textTheme.bodySmall;
    final p = rating.percent;
    return Text.rich(
      TextSpan(children: [
        TextSpan(
            text: rating.label,
            style: base?.copyWith(color: color, fontWeight: FontWeight.w600)),
        if (p != null)
          TextSpan(
              text: ' · $p % von ${rating.total}',
              style: base?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ]),
    );
  }
}

/// Dialog zum Bearbeiten der Tags. Liefert die neuen Tags oder null.
Future<List<String>?> showTagEditor(
    BuildContext context, List<String> current) {
  final tags = List.of(current);
  final controller = TextEditingController();
  return showDialog<List<String>>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        void add(String text) {
          final next = cleanTags([...tags, ...text.split(',')]);
          setState(() {
            tags
              ..clear()
              ..addAll(next);
            controller.clear();
          });
        }

        final lower = tags.map((t) => t.toLowerCase()).toSet();
        final full = tags.length >= maxTags;
        return AlertDialog(
          title: const Text('Tags'),
          content: SizedBox(
            width: 400,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                      'Schlagworte helfen anderen, deinen Modus zu finden, '
                      'wenn du ihn veröffentlichst. Höchstens $maxTags.',
                      style: Theme.of(ctx).textTheme.bodySmall),
                  const SizedBox(height: 12),
                  if (tags.isNotEmpty)
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final t in tags)
                          InputChip(
                            label: Text('#$t'),
                            onDeleted: () => setState(() => tags.remove(t)),
                          ),
                      ],
                    ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: controller,
                    enabled: !full,
                    maxLength: maxTagLength,
                    textInputAction: TextInputAction.done,
                    decoration: InputDecoration(
                      hintText: full ? 'Maximal $maxTags Tags' : 'Neuer Tag',
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.add),
                        onPressed: full ? null : () => add(controller.text),
                      ),
                    ),
                    onSubmitted: add,
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final s in tagSuggestions)
                        if (!lower.contains(s.toLowerCase()))
                          ActionChip(
                            label: Text(s),
                            onPressed: full ? null : () => add(s),
                          ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Abbrechen')),
            FilledButton(
                onPressed: () {
                  if (controller.text.trim().isNotEmpty) add(controller.text);
                  Navigator.pop(ctx, List.of(tags));
                },
                child: const Text('Übernehmen')),
          ],
        );
      },
    ),
  );
}

void _snack(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Veröffentlicht einen eigenen Modus (oder aktualisiert die
/// Veröffentlichung) nach Rückfrage.
Future<void> publishCustomMode(BuildContext context, String modeId) async {
  final state = AppScope.read(context);
  final author = TextEditingController(text: state.authorName);
  var mode = state.customModes.firstWhere((m) => m.id == modeId);
  final update = mode.publicId != null;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: Text(update
            ? 'Veröffentlichung aktualisieren'
            : '„${mode.rules.name}“ veröffentlichen'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                    'Name, Regeln, deine Beschreibung und die Tags werden für '
                    'alle sichtbar. Andere können den Modus übernehmen und '
                    'mit Daumen hoch oder runter bewerten.'
                    '${update ? ' Die bisherigen Bewertungen bleiben erhalten.' : ''}',
                    style: Theme.of(ctx).textTheme.bodySmall),
                const SizedBox(height: 12),
                TextField(
                  controller: author,
                  maxLength: 30,
                  decoration: const InputDecoration(
                    labelText: 'Dein Name (freiwillig)',
                    hintText: 'leer = anonym',
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: mode.tags.isEmpty
                          ? Text('Keine Tags',
                              style: Theme.of(ctx).textTheme.bodySmall)
                          : TagChips(tags: mode.tags),
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.sell_outlined, size: 18),
                      label: const Text('Tags'),
                      onPressed: () async {
                        final tags = await showTagEditor(ctx, mode.tags);
                        if (tags == null) return;
                        state.setCustomModeTags(mode.id, tags);
                        setState(() => mode = state.customModes
                            .firstWhere((m) => m.id == modeId));
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Abbrechen')),
          FilledButton.icon(
              icon: const Icon(Icons.public),
              onPressed: () => Navigator.pop(ctx, true),
              label: Text(update ? 'Aktualisieren' : 'Veröffentlichen')),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  if (author.text.trim() != state.authorName) state.setAuthorName(author.text);
  mode = state.customModes.firstWhere((m) => m.id == modeId);
  try {
    final id = await publishMode(
      deviceId: state.deviceId,
      rules: mode.rules,
      prompt: mode.prompt,
      tags: mode.tags,
      author: state.authorName,
      publicId: mode.publicId,
    );
    state.setCustomModePublicId(mode.id, id);
    if (context.mounted) {
      _snack(context,
          update ? 'Veröffentlichung aktualisiert.' : '„${mode.rules.name}“ ist jetzt öffentlich.');
    }
  } on CatalogException catch (e) {
    if (context.mounted) _snack(context, e.message);
  }
}

/// Zieht die eigene Veröffentlichung zurück (der lokale Modus bleibt).
Future<bool> unpublishCustomMode(
    BuildContext context, String publicId, String name,
    {String? localId}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('„$name“ zurückziehen?'),
      content: const Text(
          'Der Modus verschwindet aus den öffentlichen Modi, seine '
          'Bewertungen gehen verloren. Deine eigene Kopie bleibt erhalten; '
          'wer ihn schon übernommen hat, behält ihn ebenfalls.'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Abbrechen')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Zurückziehen')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  final state = AppScope.read(context);
  try {
    await unpublishMode(publicId, state.deviceId);
    final local = localId ?? state.customModeForPublic(publicId)?.id;
    if (local != null) state.setCustomModePublicId(local, null);
    if (context.mounted) _snack(context, '„$name“ ist nicht mehr öffentlich.');
    return true;
  } on CatalogException catch (e) {
    if (context.mounted) _snack(context, e.message);
    return false;
  }
}
