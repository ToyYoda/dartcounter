import 'dart:math';

/// Bewertung eines öffentlichen Modus aus Daumen hoch/runter,
/// angelehnt an die Steam-Bewertungen.
class Rating {
  final int up;
  final int down;

  const Rating(this.up, this.down);

  int get total => up + down;

  /// Anteil positiver Stimmen in Prozent (0–100), null ohne Stimmen.
  int? get percent => total == 0 ? null : (up * 100 / total).round();

  /// Untere Grenze des 95-%-Wilson-Intervalls (0–1). Damit sortiert, liegen
  /// Modi mit wenigen Stimmen nicht automatisch oben: 3 von 3 positiv
  /// zählt weniger als 95 von 100.
  double get score {
    final n = total;
    if (n == 0) return 0;
    const z = 1.96;
    final p = up / n;
    return (p +
            z * z / (2 * n) -
            z * sqrt((p * (1 - p) + z * z / (4 * n)) / n)) /
        (1 + z * z / n);
  }

  /// Einstufung in Worten wie bei Steam.
  String get label {
    final p = percent;
    if (p == null) return 'Noch keine Bewertungen';
    final n = total;
    if (p >= 95 && n >= 500) return 'Äußerst positiv';
    if (p >= 80 && n >= 50) return 'Sehr positiv';
    if (p >= 80) return 'Positiv';
    if (p >= 70) return 'Größtenteils positiv';
    if (p >= 40) return 'Ausgeglichen';
    if (p >= 20) return 'Größtenteils negativ';
    if (n >= 500) return 'Äußerst negativ';
    if (n >= 50) return 'Sehr negativ';
    return 'Negativ';
  }

  /// Stufe für die Farbe: 1 positiv, 0 ausgeglichen/keine, -1 negativ.
  int get tone {
    final p = percent;
    if (p == null) return 0;
    if (p >= 70) return 1;
    if (p >= 40) return 0;
    return -1;
  }
}
