import 'dart_throw.dart';

/// Regeln eines frei beschriebenen Spielmodus ("Eigener Modus").
///
/// Die KI übersetzt die Beschreibung des Spielers einmalig in dieses
/// JSON-Format. Gespielt wird danach ohne KI: die App wertet die Regeln
/// selbst aus (siehe CustomEngine). So bleibt das Spiel deterministisch,
/// offline spielbar und online auf beiden Geräten identisch.
///
/// Aufbau (alle Ausdrücke als Text, Grammatik siehe [Expr.parse]):
/// ```json
/// {
///   "name": "T17-Jagd",
///   "description": "Klartext der Regeln für die Spieler",
///   "dartsPerTurn": 3,
///   "vars": {"score": 0},                 // Werte je Spieler + Startwert
///   "labels": {"score": "Punkte"},        // Anzeige; Namen mit _ verborgen
///   "targets": ["target"],                // Variablen mit Zielfeld (1–20, 25)
///   "onLegStart": [ ... ],                // einmal je Spieler zu Leg-Beginn
///   "onTurnStart": [ ... ],               // vor jeder Aufnahme des Werfers
///   "onDart": [{"if": "...", "set": {"score": "score + dart.score"}}],
///   "onTurnEnd": [ ... ],
///   "bust": "score > 100",                // Aufnahme ungültig, zurücksetzen
///   "endTurn": "...",                     // Aufnahme vorzeitig beenden
///   "win": "hits(T17) >= 1 && turn.sum >= 80",
///   "winCheck": "dart" | "turn",
///   "eliminated": "lives <= 0",           // Spieler scheidet aus
///   "maxRounds": 10,
///   "atLimit": {"var": "score", "best": "highest" | "lowest"}
/// }
/// ```
class CustomRules {
  final String name;
  final String description;
  final int dartsPerTurn;

  /// Spielervariablen mit Startwert, in Anzeigereihenfolge.
  final Map<String, num> vars;
  final Map<String, String> labels;

  /// Variablen, deren Wert ein Feld auf dem Board ist (1–20, 25 = Bull).
  /// Werden als Ziel auf einer Dartscheibe hervorgehoben.
  final List<String> targetVars;
  final List<RuleAction> onLegStart;
  final List<RuleAction> onTurnStart;
  final List<RuleAction> onDart;
  final List<RuleAction> onTurnEnd;
  final Expr? bust;
  final Expr? endTurn;
  final Expr win;
  final bool winCheckPerDart;
  final Expr? eliminated;
  final int? maxRounds;
  final String? limitVar;
  final bool limitHighest;

  /// Das Original-JSON (wird gespeichert und online übertragen).
  final Map<String, dynamic> raw;

  CustomRules._({
    required this.name,
    required this.description,
    required this.dartsPerTurn,
    required this.vars,
    required this.labels,
    required this.targetVars,
    required this.onLegStart,
    required this.onTurnStart,
    required this.onDart,
    required this.onTurnEnd,
    required this.bust,
    required this.endTurn,
    required this.win,
    required this.winCheckPerDart,
    required this.eliminated,
    required this.maxRounds,
    required this.limitVar,
    required this.limitHighest,
    required this.raw,
  });

  /// Sichtbare Variablen (ohne führenden Unterstrich).
  List<String> get visibleVars =>
      vars.keys.where((k) => !k.startsWith('_')).toList();

  String labelOf(String v) => labels[v] ?? v;

  Map<String, dynamic> toJson() => raw;

  /// Prüft und übersetzt das JSON. Wirft [FormatException] mit einer
  /// verständlichen Meldung (wird bei Fehlern an die KI zurückgegeben).
  factory CustomRules.fromJson(Map<String, dynamic> json) {
    String str(String key, {bool required = false}) {
      final v = json[key];
      if (v == null) {
        if (required) throw FormatException('Feld "$key" fehlt.');
        return '';
      }
      if (v is! String) throw FormatException('Feld "$key" muss Text sein.');
      return v;
    }

    final name = str('name', required: true).trim();
    if (name.isEmpty) throw const FormatException('Der Modus braucht einen Namen.');

    final darts = json['dartsPerTurn'] ?? 3;
    if (darts is! int || darts < 1 || darts > 9) {
      throw const FormatException('"dartsPerTurn" muss eine Zahl von 1 bis 9 sein.');
    }

    final varsJson = json['vars'];
    final vars = <String, num>{};
    if (varsJson is Map) {
      varsJson.forEach((k, v) {
        final key = k.toString();
        if (!RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(key) ||
            _reserved.contains(key)) {
          throw FormatException('Ungültiger Variablenname "$key".');
        }
        if (v is! num) {
          throw FormatException('Startwert von "$key" muss eine Zahl sein.');
        }
        vars[key] = v;
      });
    } else if (varsJson != null) {
      throw const FormatException('"vars" muss ein Objekt sein.');
    }
    if (vars.length > 12) {
      throw const FormatException('Höchstens 12 Variablen erlaubt.');
    }

    final labels = <String, String>{};
    final labelsJson = json['labels'];
    if (labelsJson is Map) {
      labelsJson.forEach((k, v) => labels[k.toString()] = v.toString());
    }

    final scope = vars.keys.toSet();

    // Zielvariablen: ausdrücklich angegeben oder am Namen erkennbar.
    final targetVars = <String>[];
    final targetsJson = json['targets'];
    if (targetsJson is List) {
      for (final t in targetsJson) {
        if (vars.containsKey(t.toString())) targetVars.add(t.toString());
      }
    } else {
      for (final v in vars.keys) {
        final n = v.toLowerCase();
        final l = (labels[v] ?? '').toLowerCase();
        if (n.contains('target') || n.contains('ziel') || l.contains('ziel')) {
          targetVars.add(v);
        }
      }
    }
    Expr? expr(String key) {
      final v = json[key];
      if (v == null || (v is String && v.trim().isEmpty)) return null;
      if (v is bool) return Expr.parse(v ? '1' : '0', scope);
      if (v is num) return Expr.parse('$v', scope);
      if (v is! String) throw FormatException('"$key" muss ein Ausdruck sein.');
      try {
        return Expr.parse(v, scope);
      } on FormatException catch (e) {
        throw FormatException('In "$key": ${e.message}');
      }
    }

    List<RuleAction> actions(String key) {
      final v = json[key];
      if (v == null) return const [];
      if (v is! List) throw FormatException('"$key" muss eine Liste sein.');
      final result = <RuleAction>[];
      for (var i = 0; i < v.length; i++) {
        final a = v[i];
        if (a is! Map) throw FormatException('$key[$i] muss ein Objekt sein.');
        try {
          result.add(RuleAction.fromJson(Map<String, dynamic>.from(a), scope));
        } on FormatException catch (e) {
          throw FormatException('In $key[$i]: ${e.message}');
        }
      }
      return result;
    }

    final win = expr('win');
    if (win == null) throw const FormatException('Feld "win" (Siegbedingung) fehlt.');

    final maxRounds = json['maxRounds'];
    if (maxRounds != null && (maxRounds is! int || maxRounds < 1)) {
      throw const FormatException('"maxRounds" muss eine positive Zahl sein.');
    }

    String? limitVar;
    var limitHighest = true;
    final atLimit = json['atLimit'];
    if (atLimit is Map) {
      limitVar = atLimit['var']?.toString();
      limitHighest = atLimit['best']?.toString() != 'lowest';
    }
    if (maxRounds != null) {
      limitVar ??= vars.keys.isEmpty ? null : vars.keys.first;
      if (limitVar == null || !vars.containsKey(limitVar)) {
        throw const FormatException(
            '"atLimit.var" muss eine Variable aus "vars" sein.');
      }
    }

    final winCheck = json['winCheck']?.toString() ?? 'dart';
    if (winCheck != 'dart' && winCheck != 'turn') {
      throw const FormatException('"winCheck" muss "dart" oder "turn" sein.');
    }

    if (maxRounds == null && json['eliminated'] == null) {
      // Ohne Rundenlimit muss das Spiel über "win" enden können; mehr lässt
      // sich hier nicht prüfen.
    }

    return CustomRules._(
      name: name,
      description: str('description').trim(),
      dartsPerTurn: darts,
      vars: vars,
      labels: labels,
      targetVars: targetVars,
      onLegStart: actions('onLegStart'),
      onTurnStart: actions('onTurnStart'),
      onDart: actions('onDart'),
      onTurnEnd: actions('onTurnEnd'),
      bust: expr('bust'),
      endTurn: expr('endTurn'),
      win: win,
      winCheckPerDart: winCheck == 'dart',
      eliminated: expr('eliminated'),
      maxRounds: maxRounds as int?,
      limitVar: limitVar,
      limitHighest: limitHighest,
      raw: Map<String, dynamic>.from(json),
    );
  }

  /// Technische Regeln lesbar, zur Kontrolle vor dem Spielen.
  List<String> get technicalSummary {
    String vs(Map<String, num> m) =>
        m.entries.map((e) => '${labelOf(e.key)} = ${_fmt(e.value)}').join(', ');
    String acts(List<RuleAction> list) => list
        .map((a) =>
            '${a.condSource == null ? '' : 'wenn ${a.condSource}: '}'
            '${a.sets.entries.map((e) => '${e.key} ← ${e.value.source}').join(', ')}')
        .join('\n');
    return [
      '$dartsPerTurn Darts pro Aufnahme',
      if (vars.isNotEmpty) 'Start: ${vs(vars)}',
      if (onLegStart.isNotEmpty) 'Zu Beginn:\n${acts(onLegStart)}',
      if (onTurnStart.isNotEmpty) 'Vor jeder Aufnahme:\n${acts(onTurnStart)}',
      if (onDart.isNotEmpty) 'Nach jedem Dart:\n${acts(onDart)}',
      if (onTurnEnd.isNotEmpty) 'Nach jeder Aufnahme:\n${acts(onTurnEnd)}',
      if (bust != null) 'Überworfen (Aufnahme zählt nicht), wenn: ${bust!.source}',
      if (endTurn != null) 'Aufnahme endet vorzeitig, wenn: ${endTurn!.source}',
      'Sieg ${winCheckPerDart ? '(nach jedem Dart)' : '(nach der Aufnahme)'}: ${win.source}',
      if (eliminated != null) 'Scheidet aus, wenn: ${eliminated!.source}',
      if (maxRounds != null)
        'Nach $maxRounds Runden gewinnt ${limitHighest ? 'der höchste' : 'der niedrigste'} Wert von ${labelOf(limitVar!)} (bei Gleichstand weiter)',
    ];
  }
}

String _fmt(num v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

String formatRuleValue(num v) => _fmt(v);

/// Namen, die keine Spielervariable sein dürfen.
const _reserved = {
  'dart', 'turn', 'round', 'players', 'me', 'start', 'others',
  'true', 'false', 'and', 'or', 'not', 'MISS', 'BULL', 'SBULL',
};

/// Eine Aktion: wenn [cond] gilt, werden Variablen neu gesetzt.
/// Schlüssel `others.x` setzt `x` bei jedem (noch aktiven) Gegner; im
/// Ausdruck meinen Variablen dann den Gegner, `me.x` den Werfer.
class RuleAction {
  final Expr? cond;
  final Map<String, Expr> sets;

  RuleAction(this.cond, this.sets);

  String? get condSource => cond?.source;

  factory RuleAction.fromJson(Map<String, dynamic> json, Set<String> scope) {
    final c = json['if'];
    final cond = c == null ? null : Expr.parse(c.toString(), scope);
    final s = json['set'];
    if (s is! Map || s.isEmpty) {
      throw const FormatException('"set" fehlt oder ist leer.');
    }
    final sets = <String, Expr>{};
    s.forEach((k, v) {
      final key = k.toString();
      final name = key.startsWith('others.') ? key.substring(7) : key;
      if (!scope.contains(name)) {
        throw FormatException('"$key" ist keine Variable aus "vars".');
      }
      sets[key] = Expr.parse(v.toString(), scope);
    });
    return RuleAction(cond, sets);
  }
}

// ------------------------------------------------------------ Ausdrücke

/// Werte, die ein Ausdruck lesen kann.
abstract class RuleScope {
  /// Variable des Spielers, um den es gerade geht.
  num own(String name);

  /// Variable des Werfers.
  num me(String name);

  /// Variable des Werfers zu Beginn der Aufnahme.
  num start(String name);

  /// Werte dieser Variable bei allen anderen aktiven Spielern.
  List<num> others(String name);

  DartThrow? get dart;
  int get dartIndex;
  List<DartThrow> get turnDarts;
  int get round;
  int get playerCount;

  /// Zufallszahl von [min] bis [max] (beide eingeschlossen). Reproduzierbar:
  /// dieselbe Partie liefert beim Neuberechnen dieselben Zahlen.
  int random(int min, int max);
}

typedef _Eval = num Function(RuleScope s);

/// Kodierung eines Dart-Literals: Multiplikator * 100 + Segment.
/// T17 = 317, D20 = 220, S5 = 105, BULL = 225, SBULL = 125, MISS = 0.
int dartCode(DartThrow d) => d.isMiss ? 0 : d.multiplier * 100 + d.segment;

/// Ein übersetzter Ausdruck.
///
/// Grammatik: Zahlen, `+ - * / %`, Vergleiche `== != < <= > >=`,
/// `&& || !` (auch `and or not`), `a ? b : c`, Klammern.
/// Wahr = ungleich 0; Vergleiche liefern 1 oder 0.
///
/// Namen:
///  * Spielervariablen (aus "vars"), `me.x`, `start.x` (Wert zu Beginn der
///    Aufnahme)
///  * `dart` (Code des Darts, vergleichbar mit Literalen wie `T17`, `D20`,
///    `S5`, `BULL`, `SBULL`, `MISS`), `dart.segment` (0–20, 25),
///    `dart.mult`, `dart.score`, `dart.single`, `dart.double`,
///    `dart.triple`, `dart.miss`, `dart.bull`, `dart.index` (1, 2, 3 …)
///  * `turn.sum`, `turn.darts`, `turn.singles`, `turn.doubles`,
///    `turn.triples`, `turn.misses`, `turn.bulls`
///  * `round` (1, 2, …), `players`
///  * Funktionen: `min(…)`, `max(…)`, `abs(x)`, `floor(x)`,
///    `hits(T17)` (Darts dieser Aufnahme genau auf T17),
///    `segHits(17)` (Darts auf Segment 17, egal welcher Ring),
///    `marks(17)` (Summe der Multiplikatoren auf Segment 17),
///    `othersMax(x)`, `othersMin(x)`, `othersSum(x)`, `allMax(x)`,
///    `allMin(x)`, `othersCount(x)` (Gegner, bei denen x ≠ 0),
///    `random(a, b)` (ganze Zufallszahl von a bis b)
class Expr {
  final String source;
  final _Eval _eval;

  Expr._(this.source, this._eval);

  num eval(RuleScope s) {
    final v = _eval(s);
    return v.isFinite ? v : 0;
  }

  bool test(RuleScope s) => eval(s) != 0;

  static Expr parse(String source, Set<String> vars) {
    if (source.length > 500) {
      throw const FormatException('Ausdruck ist zu lang.');
    }
    final p = _Parser(source, vars);
    final e = p.parseExpression();
    p.expectEnd();
    return Expr._(source, e);
  }
}

class _Tok {
  final String type; // num, id, op, end
  final String text;
  final num value;
  const _Tok(this.type, this.text, [this.value = 0]);
}

class _Parser {
  final String src;
  final Set<String> vars;
  final List<_Tok> toks = [];
  int pos = 0;

  _Parser(this.src, this.vars) {
    _lex();
  }

  static const _ops = [
    '&&', '||', '==', '!=', '<=', '>=', '<', '>', '+', '-', '*', '/', '%',
    '!', '(', ')', ',', '?', ':', '=',
  ];

  void _lex() {
    var i = 0;
    while (i < src.length) {
      final c = src[i];
      if (c.trim().isEmpty) {
        i++;
        continue;
      }
      final numMatch = RegExp(r'\d+(\.\d+)?').matchAsPrefix(src, i);
      if (numMatch != null) {
        toks.add(_Tok('num', numMatch[0]!, num.parse(numMatch[0]!)));
        i = numMatch.end;
        continue;
      }
      final idMatch = RegExp(r'[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)?')
          .matchAsPrefix(src, i);
      if (idMatch != null) {
        final t = idMatch[0]!;
        if (t == 'and') {
          toks.add(const _Tok('op', '&&'));
        } else if (t == 'or') {
          toks.add(const _Tok('op', '||'));
        } else if (t == 'not') {
          toks.add(const _Tok('op', '!'));
        } else {
          toks.add(_Tok('id', t));
        }
        i = idMatch.end;
        continue;
      }
      String? op;
      for (final o in _ops) {
        if (src.startsWith(o, i)) {
          op = o;
          break;
        }
      }
      if (op == null) throw FormatException('Unbekanntes Zeichen "$c" in "$src".');
      toks.add(_Tok('op', op == '=' ? '==' : op));
      i += op.length;
    }
    toks.add(const _Tok('end', ''));
  }

  _Tok get peek => toks[pos];
  _Tok next() => toks[pos++];

  bool accept(String op) {
    if (peek.type == 'op' && peek.text == op) {
      pos++;
      return true;
    }
    return false;
  }

  void expect(String op) {
    if (!accept(op)) {
      throw FormatException('"$op" erwartet in "$src".');
    }
  }

  void expectEnd() {
    if (peek.type != 'end') {
      throw FormatException('Unerwartet "${peek.text}" in "$src".');
    }
  }

  _Eval parseExpression() => _ternary();

  _Eval _ternary() {
    final c = _or();
    if (accept('?')) {
      final a = _ternary();
      expect(':');
      final b = _ternary();
      return (s) => c(s) != 0 ? a(s) : b(s);
    }
    return c;
  }

  _Eval _or() {
    var l = _and();
    while (accept('||')) {
      final a = l, b = _and();
      l = (s) => a(s) != 0 || b(s) != 0 ? 1 : 0;
    }
    return l;
  }

  _Eval _and() {
    var l = _cmp();
    while (accept('&&')) {
      final a = l, b = _cmp();
      l = (s) => a(s) != 0 && b(s) != 0 ? 1 : 0;
    }
    return l;
  }

  _Eval _cmp() {
    var l = _add();
    while (peek.type == 'op' &&
        const ['==', '!=', '<', '<=', '>', '>='].contains(peek.text)) {
      final op = next().text;
      final a = l, b = _add();
      l = switch (op) {
        '==' => (s) => a(s) == b(s) ? 1 : 0,
        '!=' => (s) => a(s) != b(s) ? 1 : 0,
        '<' => (s) => a(s) < b(s) ? 1 : 0,
        '<=' => (s) => a(s) <= b(s) ? 1 : 0,
        '>' => (s) => a(s) > b(s) ? 1 : 0,
        _ => (s) => a(s) >= b(s) ? 1 : 0,
      };
    }
    return l;
  }

  _Eval _add() {
    var l = _mul();
    while (peek.type == 'op' && (peek.text == '+' || peek.text == '-')) {
      final op = next().text;
      final a = l, b = _mul();
      l = op == '+' ? (s) => a(s) + b(s) : (s) => a(s) - b(s);
    }
    return l;
  }

  _Eval _mul() {
    var l = _unary();
    while (peek.type == 'op' &&
        (peek.text == '*' || peek.text == '/' || peek.text == '%')) {
      final op = next().text;
      final a = l, b = _unary();
      l = switch (op) {
        '*' => (s) => a(s) * b(s),
        '/' => (s) {
            final d = b(s);
            return d == 0 ? 0 : a(s) / d;
          },
        _ => (s) {
            final d = b(s);
            return d == 0 ? 0 : a(s) % d;
          },
      };
    }
    return l;
  }

  _Eval _unary() {
    if (accept('-')) {
      final a = _unary();
      return (s) => -a(s);
    }
    if (accept('!')) {
      final a = _unary();
      return (s) => a(s) == 0 ? 1 : 0;
    }
    return _primary();
  }

  _Eval _primary() {
    final t = next();
    if (t.type == 'num') {
      final v = t.value;
      return (_) => v;
    }
    if (t.type == 'op' && t.text == '(') {
      final e = parseExpression();
      expect(')');
      return e;
    }
    if (t.type == 'id') {
      if (accept('(')) return _call(t.text);
      return _ident(t.text);
    }
    throw FormatException('Unerwartet "${t.text}" in "$src".');
  }

  List<_Eval> _args() {
    final args = <_Eval>[];
    if (accept(')')) return args;
    do {
      args.add(parseExpression());
    } while (accept(','));
    expect(')');
    return args;
  }

  String _varArg(String fn) {
    final t = next();
    if (t.type != 'id' || !vars.contains(t.text)) {
      throw FormatException('$fn(...) braucht eine Variable aus "vars".');
    }
    expect(')');
    return t.text;
  }

  _Eval _call(String fn) {
    switch (fn) {
      case 'othersMax':
      case 'othersMin':
      case 'othersSum':
      case 'othersCount':
      case 'allMax':
      case 'allMin':
        final v = _varArg(fn);
        return (s) {
          final list = s.others(v);
          if (fn.startsWith('all')) list.add(s.own(v));
          if (fn == 'othersSum') return list.fold<num>(0, (a, b) => a + b);
          if (fn == 'othersCount') return list.where((x) => x != 0).length;
          if (list.isEmpty) return 0;
          return fn.endsWith('Max')
              ? list.reduce((a, b) => a > b ? a : b)
              : list.reduce((a, b) => a < b ? a : b);
        };
    }
    final args = _args();
    void arity(int n) {
      if (args.length != n) {
        throw FormatException('$fn(...) braucht $n Argument(e).');
      }
    }

    switch (fn) {
      case 'min':
      case 'max':
        if (args.isEmpty) throw FormatException('$fn(...) braucht Argumente.');
        final isMin = fn == 'min';
        return (s) {
          var r = args.first(s);
          for (final a in args.skip(1)) {
            final v = a(s);
            if (isMin ? v < r : v > r) r = v;
          }
          return r;
        };
      case 'random':
        arity(2);
        return (s) => s.random(args[0](s).floor(), args[1](s).floor());
      case 'abs':
        arity(1);
        return (s) => args[0](s).abs();
      case 'floor':
        arity(1);
        return (s) => args[0](s).floor();
      case 'hits':
        arity(1);
        return (s) {
          final code = args[0](s);
          return s.turnDarts.where((d) => dartCode(d) == code).length;
        };
      case 'segHits':
        arity(1);
        return (s) {
          final seg = args[0](s);
          return s.turnDarts.where((d) => !d.isMiss && d.segment == seg).length;
        };
      case 'marks':
        arity(1);
        return (s) {
          final seg = args[0](s);
          return s.turnDarts
              .where((d) => !d.isMiss && d.segment == seg)
              .fold<int>(0, (a, d) => a + d.multiplier);
        };
    }
    throw FormatException('Unbekannte Funktion "$fn".');
  }

  _Eval _ident(String name) {
    if (vars.contains(name)) return (s) => s.own(name);
    if (name.startsWith('me.') && vars.contains(name.substring(3))) {
      final v = name.substring(3);
      return (s) => s.me(v);
    }
    if (name.startsWith('start.') && vars.contains(name.substring(6))) {
      final v = name.substring(6);
      return (s) => s.start(v);
    }
    switch (name) {
      case 'true':
        return (_) => 1;
      case 'false':
        return (_) => 0;
      case 'round':
        return (s) => s.round;
      case 'players':
        return (s) => s.playerCount;
      case 'dart':
        return (s) => s.dart == null ? -1 : dartCode(s.dart!);
      case 'dart.segment':
        return (s) => s.dart?.segment ?? 0;
      case 'dart.mult':
        return (s) => s.dart == null || s.dart!.isMiss ? 0 : s.dart!.multiplier;
      case 'dart.score':
        return (s) => s.dart?.score ?? 0;
      case 'dart.single':
        return (s) => s.dart != null && !s.dart!.isMiss && s.dart!.multiplier == 1 ? 1 : 0;
      case 'dart.double':
        return (s) => s.dart?.isDouble == true ? 1 : 0;
      case 'dart.triple':
        return (s) => s.dart?.isTriple == true ? 1 : 0;
      case 'dart.miss':
        return (s) => s.dart?.isMiss == true ? 1 : 0;
      case 'dart.bull':
        return (s) => s.dart?.segment == 25 ? 1 : 0;
      case 'dart.index':
        return (s) => s.dartIndex;
      case 'turn.sum':
        return (s) => s.turnDarts.fold<int>(0, (a, d) => a + d.score);
      case 'turn.darts':
        return (s) => s.turnDarts.length;
      case 'turn.singles':
        return (s) =>
            s.turnDarts.where((d) => !d.isMiss && d.multiplier == 1).length;
      case 'turn.doubles':
        return (s) => s.turnDarts.where((d) => d.isDouble).length;
      case 'turn.triples':
        return (s) => s.turnDarts.where((d) => d.isTriple).length;
      case 'turn.misses':
        return (s) => s.turnDarts.where((d) => d.isMiss).length;
      case 'turn.bulls':
        return (s) => s.turnDarts.where((d) => d.segment == 25).length;
      case 'MISS':
        return (_) => 0;
      case 'BULL':
      case 'DBULL':
        return (_) => 225;
      case 'SBULL':
        return (_) => 125;
    }
    final lit = RegExp(r'^([SDTsdt])(\d{1,2})$').firstMatch(name);
    if (lit != null) {
      final seg = int.parse(lit[2]!);
      final m = 'SDT'.indexOf(lit[1]!.toUpperCase()) + 1;
      if (DartThrow.isValid(seg, m) && seg != 0) {
        final code = m * 100 + seg;
        return (_) => code;
      }
    }
    throw FormatException('Unbekannter Name "$name".');
  }
}
