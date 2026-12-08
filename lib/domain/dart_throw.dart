/// Ein einzelner Dartwurf.
///
/// [segment]: 0 = daneben (Miss), 1–20, 25 = Bull.
/// [multiplier]: 1 = Single, 2 = Double, 3 = Triple (Bull nur 1 oder 2).
class DartThrow {
  final int segment;
  final int multiplier;

  const DartThrow(this.segment, this.multiplier);

  const DartThrow.miss()
      : segment = 0,
        multiplier = 1;

  static bool isValid(int segment, int multiplier) {
    if (segment == 0) return multiplier == 1;
    if (segment == 25) return multiplier == 1 || multiplier == 2;
    return segment >= 1 && segment <= 20 && multiplier >= 1 && multiplier <= 3;
  }

  int get score => segment * multiplier;
  bool get isMiss => segment == 0;
  bool get isDouble => multiplier == 2 && segment > 0;
  bool get isTriple => multiplier == 3;

  String get label {
    if (isMiss) return 'Miss';
    if (segment == 25) return multiplier == 2 ? 'Bull' : '25';
    switch (multiplier) {
      case 2:
        return 'D$segment';
      case 3:
        return 'T$segment';
      default:
        return '$segment';
    }
  }

  Map<String, dynamic> toJson() => {'s': segment, 'm': multiplier};

  factory DartThrow.fromJson(Map<String, dynamic> json) =>
      DartThrow(json['s'] as int, json['m'] as int);

  @override
  bool operator ==(Object other) =>
      other is DartThrow &&
      other.segment == segment &&
      other.multiplier == multiplier;

  @override
  int get hashCode => segment * 4 + multiplier;

  @override
  String toString() => label;
}
