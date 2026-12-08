import 'package:flutter/material.dart';

import '../domain/player.dart';
import 'app_scope.dart';
import 'stats_screen.dart';
import 'responsive.dart';

class PlayersScreen extends StatelessWidget {
  const PlayersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final active = state.activePlayers;
    final archived = state.players.where((p) => p.archived).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Spieler')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => addPlayerDialog(context),
        icon: const Icon(Icons.person_add),
        label: const Text('Spieler anlegen'),
      ),
      body: active.isEmpty && archived.isEmpty
          ? const Center(child: Text('Noch keine Spieler angelegt.'))
          : ListView(
              padding: readablePadding(
                  context, const EdgeInsets.only(bottom: 96)),
              children: [
                for (final p in active) _PlayerTile(player: p),
                if (archived.isNotEmpty) ...[
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 24, 16, 8),
                    child: Text('Archiviert'),
                  ),
                  for (final p in archived) _PlayerTile(player: p),
                ],
              ],
            ),
    );
  }
}

class _PlayerTile extends StatelessWidget {
  final Player player;

  const _PlayerTile({required this.player});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.read(context);
    return ListTile(
      leading: CircleAvatar(
          child: Text(player.name.isEmpty ? '?' : player.name[0].toUpperCase())),
      title: Text(player.name),
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => PlayerStatsScreen(playerId: player.id))),
      trailing: PopupMenuButton<String>(
        onSelected: (value) async {
          switch (value) {
            case 'rename':
              final name = await nameDialog(context,
                  title: 'Spieler umbenennen', initial: player.name);
              if (name != null) state.renamePlayer(player.id, name);
              break;
            case 'archive':
              state.setArchived(player.id, !player.archived);
              break;
          }
        },
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'rename', child: Text('Umbenennen')),
          PopupMenuItem(
              value: 'archive',
              child: Text(player.archived ? 'Wiederherstellen' : 'Archivieren')),
        ],
      ),
    );
  }
}

Future<Player?> addPlayerDialog(BuildContext context) async {
  final name = await nameDialog(context, title: 'Neuer Spieler');
  if (name == null || !context.mounted) return null;
  return AppScope.read(context).addPlayer(name);
}

Future<String?> nameDialog(BuildContext context,
    {required String title, String initial = ''}) {
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) {
      void submit() {
        final text = controller.text.trim();
        if (text.isNotEmpty) Navigator.pop(ctx, text);
      }

      return AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Name'),
          onSubmitted: (_) => submit(),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Abbrechen')),
          FilledButton(onPressed: submit, child: const Text('Speichern')),
        ],
      );
    },
  );
}
