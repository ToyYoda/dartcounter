import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../data/app_state.dart';
import '../domain/game_config.dart';
import '../domain/player.dart';
import '../online/config.dart';
import '../online/online_session.dart';
import '../online/pairing.dart';
import 'camera_mode_screen.dart';
import 'app_scope.dart';
import 'game_screen.dart';
import 'pairing_screen.dart';
import 'players_screen.dart';
import 'theme.dart';

/// Online spielen: Raum erstellen oder mit Code beitreten.
class OnlineScreen extends StatefulWidget {
  const OnlineScreen({super.key});

  @override
  State<OnlineScreen> createState() => _OnlineScreenState();
}

class _OnlineScreenState extends State<OnlineScreen> {
  String? _meId;
  late GameMode _mode;
  late int _startScore;
  late bool _doubleIn;
  late bool _doubleOut;
  late CricketScoring _scoring;
  late int _legsToWin;
  final _codeController = TextEditingController();
  bool _init = false;

  /// Gekoppeltes Kamera-Gerät für dieses Spiel nutzen.
  bool _useCamDevice = true;

  DevicePairing? _camPairing(AppState state) {
    final p = state.pairing;
    if (p == null || p.role != PairRole.main || !_useCamDevice) return null;
    return p;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    final last = AppScope.read(context).lastConfig;
    // Eigene Modi gibt es online noch nicht.
    _mode = last.mode == GameMode.custom ? GameMode.x01 : last.mode;
    _startScore = last.startScore;
    _doubleIn = last.doubleIn;
    _doubleOut = last.doubleOut;
    _scoring = last.cricketScoring;
    _legsToWin = last.legsToWin;
    _meId = _defaultMe(AppScope.read(context));
    _init = true;
  }

  /// Vorauswahl: das einzige Profil oder der erste Spieler des letzten Spiels.
  String? _defaultMe(AppState state) {
    final players = state.activePlayers;
    if (players.isEmpty) return null;
    if (players.length == 1) return players.first.id;
    final matches = state.matches;
    if (matches.isNotEmpty) {
      for (final id in matches.last.playerIds) {
        if (players.any((p) => p.id == id)) return id;
      }
    }
    return players.first.id;
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Player? _me(List<Player> players) {
    for (final p in players) {
      if (p.id == _meId) return p;
    }
    return null;
  }

  void _open(OnlineSession session) {
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => OnlineRoomScreen(session: session)));
  }

  void _create(Player me) {
    final state = AppScope.read(context);
    final config = GameConfig(
      mode: _mode,
      startScore: _startScore,
      doubleIn: _doubleIn,
      doubleOut: _doubleOut,
      cricketScoring: _scoring,
      legsToWin: _legsToWin,
      perTurnInput: state.lastConfig.perTurnInput,
    );
    _open(OnlineSession(
      state: state,
      me: me,
      isHost: true,
      code: OnlineSession.randomCode(),
      config: config,
      camPairing: _camPairing(state),
    ));
  }

  void _join(Player me) {
    final code = _codeController.text.trim().toUpperCase();
    if (code.length < 4) return;
    final state = AppScope.read(context);
    _open(OnlineSession(
      state: state,
      me: me,
      isHost: false,
      code: code,
      camPairing: _camPairing(state),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final players = state.activePlayers;
    final me = _me(players);
    final theme = Theme.of(context);
    final configured = !signalingUrl.contains('CHANGE-ME');

    return Scaffold(
      appBar: AppBar(title: const Text('Online spielen')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (!configured)
                const Card(
                  color: BoardColors.redDark,
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                        'Der Online-Server ist noch nicht eingerichtet '
                        '(siehe server/README.md).'),
                  ),
                ),
              Text('Ich spiele als', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              if (players.isEmpty)
                OutlinedButton.icon(
                  onPressed: () async {
                    final p = await addPlayerDialog(context);
                    if (p != null) setState(() => _meId = p.id);
                  },
                  icon: const Icon(Icons.person_add),
                  label: const Text('Spieler anlegen'),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final p in players)
                      ChoiceChip(
                        label: Text(p.name),
                        selected: p.id == _meId,
                        onSelected: (_) => setState(() => _meId = p.id),
                      ),
                  ],
                ),
              const Divider(height: 40),
              _CameraSection(
                pairing: state.pairing,
                useCamDevice: _useCamDevice,
                onUseCamDevice: (v) => setState(() => _useCamDevice = v),
              ),
              const Divider(height: 40),
              Text('Neues Spiel erstellen',
                  style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 301, label: Text('301')),
                  ButtonSegment(value: 501, label: Text('501')),
                  ButtonSegment(value: 0, label: Text('Cricket')),
                ],
                selected: {_mode == GameMode.cricket ? 0 : _startScore},
                onSelectionChanged: (s) => setState(() {
                  if (s.first == 0) {
                    _mode = GameMode.cricket;
                  } else {
                    _mode = GameMode.x01;
                    _startScore = s.first;
                  }
                }),
              ),
              if (_mode == GameMode.x01) ...[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Double-In'),
                  value: _doubleIn,
                  onChanged: (v) => setState(() => _doubleIn = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Double-Out'),
                  value: _doubleOut,
                  onChanged: (v) => setState(() => _doubleOut = v),
                ),
              ] else ...[
                const SizedBox(height: 8),
                SegmentedButton<CricketScoring>(
                  segments: const [
                    ButtonSegment(
                        value: CricketScoring.standard,
                        label: Text('Standard')),
                    ButtonSegment(
                        value: CricketScoring.cutThroat,
                        label: Text('Cut-Throat')),
                    ButtonSegment(
                        value: CricketScoring.noScore,
                        label: Text('Ohne Punkte')),
                  ],
                  selected: {_scoring},
                  onSelectionChanged: (s) =>
                      setState(() => _scoring = s.first),
                ),
              ],
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Legs zum Sieg'),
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
              FilledButton.icon(
                onPressed:
                    me == null || !configured ? null : () => _create(me),
                icon: const Icon(Icons.add_link),
                label: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('Raum erstellen'),
                ),
              ),
              const Divider(height: 40),
              Text('Einem Spiel beitreten', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              TextField(
                controller: _codeController,
                textCapitalization: TextCapitalization.characters,
                maxLength: 6,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
                ],
                decoration: const InputDecoration(
                  labelText: 'Raumcode',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: me == null ||
                        !configured ||
                        _codeController.text.trim().length < 4
                    ? null
                    : () => _join(me),
                icon: const Icon(Icons.login),
                label: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('Beitreten'),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Spiel-Einstellungen legt der Ersteller fest. Video und Würfe '
                'laufen direkt zwischen euren Geräten.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kamera-Gerät koppeln, nutzen oder entkoppeln.
class _CameraSection extends StatelessWidget {
  final DevicePairing? pairing;
  final bool useCamDevice;
  final ValueChanged<bool> onUseCamDevice;

  const _CameraSection({
    required this.pairing,
    required this.useCamDevice,
    required this.onUseCamDevice,
  });

  Future<void> _unpair(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Kopplung aufheben?'),
        content: const Text('Zum erneuten Nutzen müssen die Geräte neu '
            'gekoppelt werden.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Abbrechen')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Entkoppeln')),
        ],
      ),
    );
    if (ok == true && context.mounted) AppScope.read(context).setPairing(null);
  }

  void _push(BuildContext context, Widget screen) => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = pairing;
    final children = <Widget>[
      Text('Kamera', style: theme.textTheme.titleMedium),
      const SizedBox(height: 4),
    ];
    if (p == null) {
      children.addAll([
        Text(
          'Ein zweites Gerät (z. B. Handy am Board) kann dauerhaft als Kamera '
          'gekoppelt werden. Eingegeben wird dann auf diesem Gerät.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => _push(context, const PairMainScreen()),
          icon: const Icon(Icons.qr_code),
          label: const Text('Handy als Kamera koppeln'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => _push(context, const PairCameraScreen()),
          icon: const Icon(Icons.videocam),
          label: const Text('Dieses Gerät als Kamera nutzen'),
        ),
      ]);
    } else if (p.role == PairRole.main) {
      children.addAll([
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Kamera-Gerät „${p.partnerName}“ nutzen'),
          subtitle: const Text('Auf dem Kamera-Gerät den Kamera-Modus '
              'öffnen; es verbindet sich bei jedem Spiel selbst.'),
          value: useCamDevice,
          onChanged: onUseCamDevice,
        ),
        Wrap(
          spacing: 8,
          children: [
            TextButton.icon(
              onPressed: () => _push(context, const PairMainScreen()),
              icon: const Icon(Icons.qr_code, size: 18),
              label: const Text('Neu koppeln'),
            ),
            TextButton.icon(
              onPressed: () => _unpair(context),
              icon: const Icon(Icons.link_off, size: 18),
              label: const Text('Entkoppeln'),
            ),
          ],
        ),
      ]);
    } else {
      children.addAll([
        Text('Dieses Gerät ist als Kamera für „${p.partnerName}“ gekoppelt.',
            style: theme.textTheme.bodyMedium),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: () => _push(context, CameraModeScreen(pairing: p)),
          icon: const Icon(Icons.videocam),
          label: const Text('Kamera-Modus starten'),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => _unpair(context),
            icon: const Icon(Icons.link_off, size: 18),
            label: const Text('Entkoppeln'),
          ),
        ),
      ]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}

/// Warteraum und danach das Online-Spiel.
class OnlineRoomScreen extends StatefulWidget {
  final OnlineSession session;

  const OnlineRoomScreen({super.key, required this.session});

  @override
  State<OnlineRoomScreen> createState() => _OnlineRoomScreenState();
}

class _OnlineRoomScreenState extends State<OnlineRoomScreen> {
  @override
  void initState() {
    super.initState();
    widget.session.start();
  }

  @override
  void dispose() {
    final session = widget.session;
    // Nach dem Abbau des Bildschirms schließen (verändert den App-Zustand).
    Future.microtask(session.close);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        if (session.gameStarted) {
          return GameScreen(session: session);
        }
        final theme = Theme.of(context);
        return Scaffold(
          appBar: AppBar(title: const Text('Online-Raum')),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(24),
                children: [
                  Text(
                    session.isHost
                        ? 'Gib deinem Gegner diesen Code:'
                        : 'Raumcode',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    session.code,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.displayMedium?.copyWith(
                        color: BoardColors.gold, letterSpacing: 8),
                  ),
                  if (session.isHost)
                    Center(
                      child: TextButton.icon(
                        onPressed: () => Clipboard.setData(
                            ClipboardData(text: session.code)),
                        icon: const Icon(Icons.copy, size: 18),
                        label: const Text('Code kopieren'),
                      ),
                    ),
                  const SizedBox(height: 16),
                  if (session.error != null)
                    Card(
                      color: BoardColors.redDark,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(session.error!),
                      ),
                    )
                  else
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 12),
                        Flexible(child: Text(session.status)),
                      ],
                    ),
                  const SizedBox(height: 24),
                  if (session.usesCamDevice && session.camStatus != null) ...[
                    Text(session.camStatus!,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: BoardColors.gold)),
                    const SizedBox(height: 8),
                  ],
                  if (session.cameraError != null)
                    Text(session.cameraError!,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall),
                  if (session.hasLocalVideo)
                    AspectRatio(
                      aspectRatio: 16 / 9,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.black,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: BoardColors.line),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: RTCVideoView(
                          session.localRenderer,
                          objectFit:
                              RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  Text(
                    session.usesCamDevice
                        ? 'Öffne auf dem Kamera-Gerät den Kamera-Modus. Sein '
                            'Bild erscheint hier, sobald der Gegner da ist.'
                        : 'Richte die Kamera so aus, dass dein Board gut zu '
                            'sehen ist.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
