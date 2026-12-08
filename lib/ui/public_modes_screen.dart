import 'package:flutter/material.dart';

import '../online/catalog.dart';
import 'app_scope.dart';
import 'game_screen.dart' show RulesView;
import 'mode_sharing.dart';

/// Öffentliche Modi: ansehen, suchen, nach Bewertung sortieren, bewerten
/// und übernehmen.
///
/// Mit [pick] (aus „Neues Spiel“) liefert der Bildschirm die ID des
/// übernommenen eigenen Modus zurück, damit er gleich ausgewählt ist.
class PublicModesScreen extends StatefulWidget {
  final bool pick;

  const PublicModesScreen({super.key, this.pick = false});

  @override
  State<PublicModesScreen> createState() => _PublicModesScreenState();
}

class _PublicModesScreenState extends State<PublicModesScreen> {
  final _search = TextEditingController();
  List<PublicMode>? _modes;
  String? _error;
  bool _loading = false;
  CatalogSort _sort = CatalogSort.rating;
  String? _tag;
  bool _onlyMine = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final modes = await fetchPublicModes(AppScope.read(context).deviceId);
      if (!mounted) return;
      setState(() => _modes = modes);
    } on CatalogException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _replace(PublicMode mode) {
    setState(() {
      _modes = [
        for (final m in _modes ?? <PublicMode>[]) m.id == mode.id ? mode : m
      ];
    });
  }

  Future<void> _vote(PublicMode mode, int vote) async {
    final next = mode.myVote == vote ? 0 : vote;
    try {
      final (up, down, mine) =
          await voteMode(mode.id, AppScope.read(context).deviceId, next);
      if (mounted) _replace(mode.withVote(up, down, mine));
    } on CatalogException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _open(PublicMode mode) async {
    final result = await Navigator.of(context).push<_DetailResult>(
      MaterialPageRoute(
          builder: (_) => PublicModeScreen(mode: mode, pick: widget.pick)),
    );
    if (!mounted || result == null) return;
    if (result.removed) {
      setState(() => _modes = _modes?.where((m) => m.id != mode.id).toList());
      return;
    }
    if (result.mode != null) _replace(result.mode!);
    if (result.pickedId != null) Navigator.of(context).pop(result.pickedId);
  }

  /// Häufigste Tags der Liste (für die Filter-Chips).
  List<String> _topTags(List<PublicMode> modes) {
    final counts = <String, int>{};
    final display = <String, String>{};
    for (final m in modes) {
      for (final t in m.tags) {
        final k = t.toLowerCase();
        counts[k] = (counts[k] ?? 0) + 1;
        display.putIfAbsent(k, () => t);
      }
    }
    final keys = counts.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    return [for (final k in keys.take(20)) display[k]!];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final all = _modes;
    final shown = all == null
        ? null
        : sortModes(
            filterModes(
              _onlyMine ? all.where((m) => m.mine).toList() : all,
              query: _search.text,
              tag: _tag,
            ),
            _sort);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Öffentliche Modi'),
        actions: [
          IconButton(
            tooltip: 'Neu laden',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: 'Name, Beschreibung, Tag …',
                    border: const OutlineInputBorder(),
                    isDense: true,
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () => setState(_search.clear),
                          ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.sort, size: 20),
                    const SizedBox(width: 8),
                    DropdownButton<CatalogSort>(
                      value: _sort,
                      underline: const SizedBox(),
                      onChanged: (s) => setState(() => _sort = s ?? _sort),
                      items: [
                        for (final s in CatalogSort.values)
                          DropdownMenuItem(value: s, child: Text(s.label)),
                      ],
                    ),
                    const Spacer(),
                    FilterChip(
                      label: const Text('Meine'),
                      selected: _onlyMine,
                      onSelected: (v) => setState(() => _onlyMine = v),
                    ),
                  ],
                ),
                if (all != null && all.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  TagChips(
                    tags: _topTags(all),
                    selected: _tag,
                    onTap: (t) => setState(() =>
                        _tag = _tag?.toLowerCase() == t.toLowerCase() ? null : t),
                  ),
                ],
                const SizedBox(height: 12),
                if (_loading && all == null)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Column(
                      children: [
                        Text(_error!,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: theme.colorScheme.error)),
                        const SizedBox(height: 8),
                        OutlinedButton(
                            onPressed: _load,
                            child: const Text('Erneut versuchen')),
                      ],
                    ),
                  ),
                if (shown != null && shown.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      all!.isEmpty
                          ? 'Noch keine öffentlichen Modi. Veröffentliche deinen '
                              'eigenen unter „Neues Spiel“ → „Eigener“ → Menü eines Modus.'
                          : 'Keine Modi passen zur Suche.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                if (shown != null)
                  for (final m in shown)
                    _ModeCard(
                      mode: m,
                      tag: _tag,
                      onTap: () => _open(m),
                      onVote: (v) => _vote(m, v),
                      onTag: (t) => setState(() => _tag = t),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  final PublicMode mode;
  final String? tag;
  final VoidCallback onTap;
  final void Function(int vote) onVote;
  final void Function(String tag) onTag;

  const _ModeCard({
    required this.mode,
    required this.tag,
    required this.onTap,
    required this.onVote,
    required this.onTag,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final imported = AppScope.of(context).customModeForPublic(mode.id) != null;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(mode.name, style: theme.textTheme.titleMedium),
                        Text(
                          [
                            mode.author.isEmpty ? 'Anonym' : 'von ${mode.author}',
                            if (mode.mine) 'dein Modus',
                            if (imported && !mode.mine) 'übernommen',
                          ].join(' · '),
                          style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  _VoteButtons(mode: mode, onVote: onVote),
                ],
              ),
              if (mode.description.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(mode.description,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium),
              ],
              const SizedBox(height: 8),
              if (mode.tags.isNotEmpty) ...[
                TagChips(tags: mode.tags, selected: tag, onTap: onTag),
                const SizedBox(height: 6),
              ],
              RatingText(rating: mode.rating),
            ],
          ),
        ),
      ),
    );
  }
}

class _VoteButtons extends StatelessWidget {
  final PublicMode mode;
  final void Function(int vote) onVote;

  const _VoteButtons({required this.mode, required this.onVote});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = theme.colorScheme.primary;
    final enabled = !mode.mine;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: mode.mine ? 'Eigene Modi kann man nicht bewerten' : 'Daumen hoch',
          onPressed: enabled ? () => onVote(1) : null,
          icon: Icon(
              mode.myVote == 1 ? Icons.thumb_up : Icons.thumb_up_outlined,
              color: mode.myVote == 1 ? active : null),
        ),
        Text('${mode.up}', style: theme.textTheme.labelMedium),
        IconButton(
          tooltip: mode.mine ? 'Eigene Modi kann man nicht bewerten' : 'Daumen runter',
          onPressed: enabled ? () => onVote(-1) : null,
          icon: Icon(
              mode.myVote == -1 ? Icons.thumb_down : Icons.thumb_down_outlined,
              color: mode.myVote == -1 ? active : null),
        ),
        Text('${mode.down}', style: theme.textTheme.labelMedium),
        const SizedBox(width: 4),
      ],
    );
  }
}

/// Rückgabe des Detail-Bildschirms an die Liste.
class _DetailResult {
  final PublicMode? mode;
  final String? pickedId;
  final bool removed;

  const _DetailResult({this.mode, this.pickedId, this.removed = false});
}

/// Ein öffentlicher Modus mit Regeln, Bewertung und „Übernehmen“.
class PublicModeScreen extends StatefulWidget {
  final PublicMode mode;
  final bool pick;

  const PublicModeScreen({super.key, required this.mode, this.pick = false});

  @override
  State<PublicModeScreen> createState() => _PublicModeScreenState();
}

class _PublicModeScreenState extends State<PublicModeScreen> {
  late PublicMode _mode = widget.mode;
  PublicModeDetail? _detail;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final d = await fetchPublicMode(_mode.id, AppScope.read(context).deviceId);
      if (!mounted) return;
      setState(() {
        _detail = d;
        _mode = d.mode;
      });
    } on CatalogException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _vote(int vote) async {
    final next = _mode.myVote == vote ? 0 : vote;
    try {
      final (up, down, mine) =
          await voteMode(_mode.id, AppScope.read(context).deviceId, next);
      if (mounted) setState(() => _mode = _mode.withVote(up, down, mine));
    } on CatalogException catch (e) {
      if (mounted) _snack(e.message);
    }
  }

  void _take() {
    final d = _detail!;
    final state = AppScope.read(context);
    final existing = state.customModeForPublic(_mode.id);
    final saved = existing != null && existing.publicId == _mode.id
        ? existing // eigener Modus: nichts überschreiben
        : state.importPublicMode(
            publicId: _mode.id,
            rules: d.rules,
            prompt: d.prompt,
            tags: _mode.tags,
          );
    if (widget.pick) {
      Navigator.of(context).pop(_DetailResult(mode: _mode, pickedId: saved.id));
      return;
    }
    _snack(existing != null
        ? '„${d.rules.name}“ in deinen Modi aktualisiert.'
        : '„${d.rules.name}“ ist jetzt unter deinen Modi (Neues Spiel → Eigener).');
    setState(() {});
  }

  Future<void> _report() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Modus melden?'),
        content: const Text(
            'Melde Modi mit beleidigendem oder unpassendem Inhalt. Nach '
            'mehreren Meldungen wird der Modus ausgeblendet.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Abbrechen')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Melden')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await reportMode(_mode.id, AppScope.read(context).deviceId);
      if (mounted) _snack('Danke, der Modus wurde gemeldet.');
    } on CatalogException catch (e) {
      if (mounted) _snack(e.message);
    }
  }

  Future<void> _unpublish() async {
    final done = await unpublishCustomMode(context, _mode.id, _mode.name);
    if (done && mounted) {
      Navigator.of(context).pop(const _DetailResult(removed: true));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final d = _detail;
    final state = AppScope.of(context);
    final local = state.customModeForPublic(_mode.id);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_DetailResult(mode: _mode));
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_mode.name),
          actions: [
            PopupMenuButton<String>(
              onSelected: (a) => a == 'report' ? _report() : _unpublish(),
              itemBuilder: (_) => [
                if (_mode.mine)
                  const PopupMenuItem(
                      value: 'unpublish', child: Text('Veröffentlichung zurückziehen'))
                else
                  const PopupMenuItem(value: 'report', child: Text('Melden')),
              ],
            ),
          ],
        ),
        bottomNavigationBar: d == null
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: FilledButton.icon(
                    onPressed: _mode.mine && !widget.pick && local != null
                        ? null
                        : _take,
                    icon: Icon(widget.pick
                        ? Icons.check
                        : local != null
                            ? Icons.sync
                            : Icons.download),
                    label: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(widget.pick
                          ? 'Diesen Modus spielen'
                          : _mode.mine && local != null
                              ? 'Ist schon dein Modus'
                              : local != null
                                  ? 'Aus dem Katalog aktualisieren'
                                  : 'Zu meinen Modi'),
                    ),
                  ),
                ),
              ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  _mode.author.isEmpty ? 'Anonym' : 'von ${_mode.author}',
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                if (_mode.tags.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  TagChips(tags: _mode.tags),
                ],
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: RatingText(
                              rating: _mode.rating,
                              style: theme.textTheme.bodyMedium),
                        ),
                        _VoteButtons(mode: _mode, onVote: _vote),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                if (_error != null)
                  Column(
                    children: [
                      Text(_error!,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: theme.colorScheme.error)),
                      const SizedBox(height: 8),
                      OutlinedButton(
                          onPressed: _load,
                          child: const Text('Erneut versuchen')),
                    ],
                  )
                else if (d == null)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: RulesView(rules: d.rules),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
