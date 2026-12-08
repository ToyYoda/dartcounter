import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Größe der Eingabetasten, abhängig vom verfügbaren Platz.
///
/// Spiel- und Trainingsbildschirm legen sie per [PadSize] fest; die Tasten
/// lesen sie mit [PadSize.of]. Ohne Vorgabe gilt die bisherige Größe.
class PadSize extends InheritedWidget {
  final double keyHeight;
  final double fontSize;

  const PadSize({
    super.key,
    required this.keyHeight,
    required this.fontSize,
    required super.child,
  });

  static const fallback = (keyHeight: 52.0, fontSize: 18.0);

  static ({double keyHeight, double fontSize}) of(BuildContext context) {
    final p = context.dependOnInheritedWidgetOfExactType<PadSize>();
    if (p == null) return fallback;
    return (keyHeight: p.keyHeight, fontSize: p.fontSize);
  }

  /// Tastenhöhe für [rows] Tastenreihen in [height] Pixeln Höhe.
  ///
  /// [share] ist der Anteil der Höhe, den das Tastenfeld höchstens
  /// bekommen soll; der Rest bleibt für die Anzeige.
  static PadSize fit({
    required double width,
    required double height,
    required int rows,
    required Widget child,
    double share = 1,
    double extra = 0,
  }) {
    // 6 px Abstand je Taste, 16 px Rand ums Feld.
    final perRow = (height * share - 16 - extra) / rows - 6;
    // Auf großen Bildschirmen dürfen die Tasten wachsen, auf kleinen nicht
    // kleiner als bequem antippbar.
    final maxH = width >= 700 ? 76.0 : 60.0;
    final h = perRow.clamp(36.0, maxH).toDouble();
    final font = math.min(26.0, math.max(15.0, h * 0.36));
    return PadSize(keyHeight: h, fontSize: font, child: child);
  }

  @override
  bool updateShouldNotify(PadSize old) =>
      old.keyHeight != keyHeight || old.fontSize != fontSize;
}

/// Bildschirmform für Layout-Entscheidungen.
extension ScreenShape on BoxConstraints {
  /// Breit genug, um Anzeige und Eingabe nebeneinander zu zeigen:
  /// Desktop/Tablet quer oder Handy im Querformat.
  bool get sideBySide =>
      maxWidth >= 900 || (maxWidth > maxHeight * 1.15 && maxWidth >= 560);

  /// Vergrößerung für Zahlen und Namen auf Tablets (1.0 bis 1.4).
  double get scale => (math.min(maxWidth, maxHeight * 1.2) / 480)
      .clamp(1.0, 1.4)
      .toDouble();
}

/// Innenabstand für Listen, der den Inhalt auf breiten Bildschirmen auf
/// [maxWidth] begrenzt und mittig hält.
EdgeInsets readablePadding(BuildContext context, EdgeInsets base,
    {double maxWidth = 720}) {
  final width = MediaQuery.sizeOf(context).width;
  final side = math.max(0.0, (width - maxWidth) / 2);
  return base + EdgeInsets.symmetric(horizontal: side);
}
