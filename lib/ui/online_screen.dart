import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../data/app_state.dart';
import '../domain/custom_rules.dart';
import '../domain/game_config.dart';
import '../domain/player.dart';
import '../online/config.dart';
import '../online/online_session.dart';
import '../online/pairing.dart';
import 'camera_mode_screen.dart';
import 'app_scope.dart';
import 'custom_mode_screen.dart';
import 'game_screen.dart';
import 'pairing_screen.dart';
import 'players_screen.dart';
import 'theme.dart';

/// Gut lesbares Rot für Hinweise auf dunklem Grund.
const _hintRed = Color(0xFFEF8A80);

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
  late bool _cricketRandom;
  late int _legsToWin;

  /// Eigener Modus: gewählte Regeln (werden beim Start an den Gegner
  /// geschickt, er braucht den Modus nicht gespeichert zu haben).
  CustomRules? _customRules;

  /// Nach einem Klick ohne gewählten eigenen Modus: Hinweis zeigen.
  bool _needModeHint = false;
  final _codeController = TextEditingController();
  final _scroll = ScrollController();
  bool _init = false;

  /// Nach einem Klick ohne Spielerwahl: Spielerbereich hervorheben.
  bool _needPlayerHint = false;

  /// Nach einem Klick mit zu kurzem Code: Fehler am Codefeld zeigen.
  bool _needCodeHint = false;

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
    _mode = last.mode;
    _customRules = last.customRules;
    if (_mode == GameMode.custom && _customRules == null) _mode = GameMode.x01;
    _startScore = last.startScore;
    _doubleIn = last.doubleIn;
    _doubleOut = last.doubleOut;
    _scoring = last.cricketScoring;
    _cricketRandom = last.cricketRandom;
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
    _scroll.dispose();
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

  /// Weist darauf hin, dass zuerst ein Spieler gewählt werden muss.
  void _askForPlayer(bool noPlayers) {
    setState(() => _needPlayerHint = true);
    if (_scroll.hasClients) {
      _scroll.animateTo(0,
          duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(noPlayers
            ? 'Lege zuerst oben einen Spieler an, damit dein Gegner weiß, '
                'gegen wen er spielt.'
            : 'Wähle zuerst oben aus, als wer du spielst.'),
      ));
  }

  void _selectMe(String id) => setState(() {
        _meId = id;
        _needPlayerHint = false;
      });

  bool get _modeReady => _mode != GameMode.custom || _customRules != null;

  void _tryCreate(Player? me, bool noPlayers) {
    if (me == null) return _askForPlayer(noPlayers);
    if (!_modeReady) {
      setState(() => _needModeHint = true);
      return;
    }
    _create(me);
  }

  void _tryJoin(Player? me, bool noPlayers) {
    if (me == null) return _askForPlayer(noPlayers);
    if (_codeController.text.trim().length < 4) {
      setState(() => _needCodeHint = true);
      return;
    }
    _join(me);
  }

  void _create(Player me) {
    final state = AppScope.read(context);
    final config = GameConfig(
      mode: _mode,
      startScore: _startScore,
      doubleIn: _doubleIn,
      doubleOut: _doubleOut,
      cricketScoring: _scoring,
      cricketRandom: _cricketRandom,
      legsToWin: _legsToWin,
      perTurnInput: state.lastConfig.perTurnInput,
      customRules: _mode == GameMode.custom ? _customRules : null,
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

  Future<void> _describeCustom() async {
    final result = await Navigator.of(context).push<CustomModeResult>(
        MaterialPageRoute(builder: (_) => const CustomModeScreen()));
    if (result == null || !mounted) return;
    setState(() {
      _customRules = result.rules;
      _needModeHint = false;
    });
  }

  /// Auswahl eines eigenen Modus: gespeicherte Modi und ggf. der zuletzt
  /// gespielte, nicht gespeicherte.
  Widget _customSection(BuildContext context, AppState state) {
    final theme = Theme.of(context);
    final saved = state.customModes;
    final selected = _customRules;
    final selectedRaw =
        selected == null ? null : jsonEncode(selected.toJson());
    final selectedIsSaved = selectedRaw != null &&
        saved.any((m) => jsonEncode(m.rules.toJson()) == selectedRaw);

    Widget tile(CustomRules rules, {String? subtitle}) {
      final isSel = selectedRaw != null &&
          jsonEncode(rules.toJson()) == selectedRaw;
      return ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(isSel
            ? Icons.radio_button_checked
            : Icons.radio_button_unchecked),
        title: Text(rules.name),
        subtitle: subtitle != null
            ? Text(subtitle)
            : rules.description.isEmpty
                ? null
                : Text(rules.description,
                    maxLines: 2, overflow: TextOverflow.ellipsis),
        onTap: () => setState(() {
          _customRules = rules;
          _needModeHint = false;
        }),
        trailing: IconButton(
          tooltip: 'Regeln ansehen',
          icon: const Icon(Icons.info_outline),
          onPressed: () => showRulesDialog(context, rules),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Die Regeln werden beim Start an deinen Gegner geschickt. '
          'Er muss den Modus nicht gespeichert haben.',
          style: theme.textTheme.bodySmall,
        ),
        if (_needModeHint && selected == null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Wähle zuerst einen Modus aus.',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: _hintRed)),
          ),
        const SizedBox(height: 4),
        if (selected != null && !selectedIsSaved)
          tile(selected, subtitle: 'Zuletzt gespielt, nicht gespeichert'),
        for (final m in saved) tile(m.rules),
        if (saved.isEmpty && selected == null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('Du hast noch keine eigenen Modi gespeichert.',
                style: theme.textTheme.bodyMedium),
          ),
        const SizedBox(height: 4),
        OutlinedButton.icon(
          onPressed: _describeCustom,
          icon: const Icon(Icons.auto_awesome),
          label: const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Text('Neuen Modus beschreiben'),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final players = state.activePlayers;
    final me = _me(players);
    final theme = Theme.of(context);
    final configured = !signalingUrl.contains('CHANGE-ME');
    final noPlayers = players.isEmpty;
    final codeOk = _codeController.text.trim().length >= 4;
    final canJoin = configured && me != null && codeOk;
    final playerHintColor =
        _needPlayerHint ? _hintRed : BoardColors.gold;

    return Scaffold(
      appBar: AppBar(title: const Text('Online spielen')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            controller: _scroll,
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
              if (me == null) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                        _needPlayerHint
                            ? Icons.error_outline
                            : Icons.info_outline,
                        size: 18,
                        color: playerHintColor),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        noPlayers
                            ? 'Lege einen Spieler an, um online zu spielen.'
                            : 'Tippe auf deinen Namen, um online zu spielen.',
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: playerHintColor),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              if (players.isEmpty)
                OutlinedButton.icon(
                  style: _needPlayerHint
                      ? OutlinedButton.styleFrom(
                          side: const BorderSide(
                              color: _hintRed, width: 2))
                      : null,
                  onPressed: () async {
                    final p = await addPlayerDialog(context);
                    if (p != null) _selectMe(p.id);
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
                        onSelected: (_) => _selectMe(p.id),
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
              ] else if (_mode == GameMode.custom) ...[
                const SizedBox(height: 8),
                _customSection(context, state),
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
              if (configured && me != null && _modeReady)
                FilledButton.icon(
                  onPressed: () => _create(me),
                  icon: const Icon(Icons.add_link),
                  label: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('Raum erstellen'),
                  ),
                )
              else
                OutlinedButton.icon(
                  onPressed:
                      configured ? () => _tryCreate(me, noPlayers) : null,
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
                decoration: InputDecoration(
                  labelText: 'Raumcode',
                  helperText: 'Den Code bekommst du vom Ersteller des Spiels.',
                  errorText: _needCodeHint && !codeOk
                      ? 'Der Code hat mindestens 4 Zeichen.'
                      : null,
                  border: const OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() => _needCodeHint = false),
                onSubmitted: (_) {
                  if (configured) _tryJoin(me, noPlayers);
                },
              ),
              const SizedBox(height: 8),
              // Bereit: goldener Button wie „Raum erstellen“. Sonst dezent,
              // aber klickbar, damit ein Tipp erklärt, was noch fehlt.
              if (canJoin)
                FilledButton.icon(
                  onPressed: () => _join(me!),
                  icon: const Icon(Icons.login),
                  label: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('Beitreten'),
                  ),
                )
              else
                OutlinedButton.icon(
                  onPressed:
                      configured ? () => _tryJoin(me, noPlayers) : null,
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
                            'Bild erscheint hier, sobald es verbunden ist.'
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
