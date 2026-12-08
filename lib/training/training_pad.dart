import 'package:flutter/material.dart';

import '../domain/dart_throw.dart';
import '../ui/responsive.dart';
import '../ui/theme.dart';

/// Eingabe pro Dart für das Training (Double/Triple, 1–20, Bull, Miss).
class TrainingPad extends StatefulWidget {
  final ValueChanged<DartThrow> onThrow;
  final VoidCallback? onUndo;

  /// Zielfelder, deren Tasten golden leuchten.
  final Set<int> targets;

  /// Multiplikator, der nach jedem Dart wieder gewählt ist
  /// (z. B. Doppel bei Bob's 27).
  final int defaultMultiplier;

  const TrainingPad({
    super.key,
    required this.onThrow,
    required this.onUndo,
    this.targets = const {},
    this.defaultMultiplier = 1,
  });

  @override
  State<TrainingPad> createState() => _TrainingPadState();
}

class _TrainingPadState extends State<TrainingPad> {
  late int _multiplier = widget.defaultMultiplier;

  @override
  void didUpdateWidget(covariant TrainingPad old) {
    super.didUpdateWidget(old);
    if (old.defaultMultiplier != widget.defaultMultiplier) {
      _multiplier = widget.defaultMultiplier;
    }
  }

  void _throw(int segment) {
    final m = segment == 0 ? 1 : _multiplier;
    if (!DartThrow.isValid(segment, m)) return;
    widget.onThrow(DartThrow(segment, m));
    setState(() => _multiplier = widget.defaultMultiplier);
  }

  void _toggle(int m) => setState(() => _multiplier = _multiplier == m ? 1 : m);

  static const _boardOrder = [
    20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5
  ];

  @override
  Widget build(BuildContext context) {
    final m = _multiplier;
    String numLabel(int n) => m == 2 ? 'D$n' : m == 3 ? 'T$n' : '$n';
    Color? accentFor(int n) {
      if (widget.targets.contains(n)) return BoardColors.gold;
      if (m == 1) return null;
      return _boardOrder.indexOf(n).isEven ? BoardColors.red : BoardColors.green;
    }

    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            _Key('Double', () => _toggle(2),
                highlighted: m == 2, color: BoardColors.red),
            _Key('Triple', () => _toggle(3),
                highlighted: m == 3, color: BoardColors.green),
          ]),
          for (var r = 0; r < 4; r++)
            Row(children: [
              for (var c = 1; c <= 5; c++)
                _Key(numLabel(r * 5 + c), () => _throw(r * 5 + c),
                    highlighted: widget.targets.contains(r * 5 + c),
                    color: accentFor(r * 5 + c)),
            ]),
          Row(children: [
            _Key(m == 2 ? 'Bull' : '25', m == 3 ? null : () => _throw(25),
                highlighted: widget.targets.contains(25),
                color: widget.targets.contains(25)
                    ? BoardColors.gold
                    : m == 2
                        ? BoardColors.red
                        : BoardColors.green),
            _Key('Miss', () => _throw(0), fill: BoardColors.blackSoft),
            _Key('↶', widget.onUndo, color: BoardColors.metalDark),
          ]),
        ],
      ),
    );
  }
}

class _Key extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool highlighted;
  final Color? color;
  final Color? fill;

  const _Key(this.label, this.onTap,
      {this.highlighted = false, this.color, this.fill});

  @override
  Widget build(BuildContext context) {
    final size = PadSize.of(context);
    final bg = highlighted
        ? (color ?? BoardColors.green)
        : (fill ?? BoardColors.surface);
    final fg =
        bg.computeLuminance() > 0.3 ? BoardColors.black : BoardColors.cream;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: SizedBox(
          height: size.keyHeight,
          child: TextButton(
            onPressed: onTap,
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              backgroundColor: bg,
              foregroundColor: fg,
              disabledForegroundColor: BoardColors.metalDark,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(
                  color: color ?? BoardColors.keyLine,
                  width: color != null ? 1.5 : 1,
                ),
              ),
            ),
            child: Text(label,
                style: TextStyle(
                    fontSize: size.fontSize, fontWeight: FontWeight.w700)),
          ),
        ),
      ),
    );
  }
}
