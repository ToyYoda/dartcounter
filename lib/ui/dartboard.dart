import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';

/// Gezeichnetes Steeldart-Board (Logo, Dekoration und Zielanzeige).
///
/// [highlight]: Felder (1–20, 25 = Bull), die golden hervorgehoben werden;
/// alle anderen Felder werden dann abgedunkelt.
class Dartboard extends StatelessWidget {
  final double size;
  final bool showNumbers;
  final Set<int> highlight;

  const Dartboard({
    super.key,
    this.size = 160,
    this.showNumbers = true,
    this.highlight = const {},
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _DartboardPainter(showNumbers, highlight)),
    );
  }
}

class _DartboardPainter extends CustomPainter {
  final bool showNumbers;
  final Set<int> highlight;

  _DartboardPainter(this.showNumbers, this.highlight);

  static const order = [
    20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final outer = size.shortestSide / 2;
    // Radius der Doppel-Außenkante; außen bleibt Platz für den Zahlenring.
    final r = showNumbers ? outer / 1.28 : outer / 1.06;
    double f(double mm) => r * mm / 170;

    // Schatten + Zahlenring
    canvas.drawCircle(
        c,
        outer,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.6)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    canvas.drawCircle(c, outer, Paint()..color = const Color(0xFF0C0C0C));
    canvas.drawCircle(
        c,
        outer - 1,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = BoardColors.metalDark);

    const seg = 2 * math.pi / 20;
    final rects = <double, Rect>{};
    Rect rect(double radius) =>
        rects[radius] ??= Rect.fromCircle(center: c, radius: radius);

    void wedge(double rOut, double rIn, double start, Color color) {
      final path = Path()
        ..arcTo(rect(rOut), start, seg, true)
        ..arcTo(rect(rIn), start + seg, -seg, false)
        ..close();
      canvas.drawPath(path, Paint()..color = color);
    }

    for (var i = 0; i < 20; i++) {
      final start = -math.pi / 2 - seg / 2 + i * seg;
      final dark = i.isEven;
      final single = dark ? BoardColors.black : BoardColors.cream;
      final ring = dark ? BoardColors.red : BoardColors.green;
      wedge(f(170), f(162), start, ring); // Double
      wedge(f(162), f(107), start, single); // äußeres Single
      wedge(f(107), f(99), start, ring); // Triple
      wedge(f(99), f(15.9), start, single); // inneres Single
    }

    // Bull
    canvas.drawCircle(c, f(15.9), Paint()..color = BoardColors.green);
    canvas.drawCircle(c, f(6.35), Paint()..color = BoardColors.red);

    // Drahtgeflecht
    final wire = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.6, r / 160)
      ..color = BoardColors.metal.withValues(alpha: 0.7);
    for (final mm in [170.0, 162.0, 107.0, 99.0, 15.9, 6.35]) {
      canvas.drawCircle(c, f(mm), wire);
    }
    for (var i = 0; i < 20; i++) {
      final a = -math.pi / 2 - seg / 2 + i * seg;
      final d = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(c + d * f(15.9), c + d * f(170), wire);
    }

    // Ziel hervorheben: Rest abdunkeln, Ziel golden umranden.
    if (highlight.isNotEmpty) {
      final dim = Path()..addOval(rect(f(170)));
      final glow = Path();
      for (var i = 0; i < 20; i++) {
        if (!highlight.contains(order[i])) continue;
        final start = -math.pi / 2 - seg / 2 + i * seg;
        glow.addPath(
            Path()
              ..arcTo(rect(f(170)), start, seg, true)
              ..arcTo(rect(f(15.9)), start + seg, -seg, false)
              ..close(),
            Offset.zero);
      }
      if (highlight.contains(25)) glow.addOval(rect(f(15.9)));
      canvas.drawPath(
          Path.combine(PathOperation.difference, dim, glow),
          Paint()..color = Colors.black.withValues(alpha: 0.62));
      canvas.drawPath(
          glow,
          Paint()
            ..color = BoardColors.gold.withValues(alpha: 0.55)
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(4, r / 18)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
      canvas.drawPath(
          glow,
          Paint()
            ..color = BoardColors.gold
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1.5, r / 60));
    }

    if (!showNumbers) return;
    final numberRadius = (f(170) + outer) / 2;
    final fontSize = (outer - f(170)) * 0.62;
    for (var i = 0; i < 20; i++) {
      final a = -math.pi / 2 + i * seg;
      final tp = TextPainter(
        text: TextSpan(
          text: '${order[i]}',
          style: TextStyle(
            color: highlight.contains(order[i])
                ? BoardColors.gold
                : BoardColors.metal,
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final pos = c + Offset(math.cos(a), math.sin(a)) * numberRadius;
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(a + math.pi / 2);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _DartboardPainter old) =>
      old.showNumbers != showNumbers ||
      old.highlight.length != highlight.length ||
      !old.highlight.containsAll(highlight);
}
