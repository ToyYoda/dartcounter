import 'package:dartcounter/data/storage.dart';
import 'package:dartcounter/domain/custom_rules.dart';
import 'package:dartcounter/domain/rating.dart';
import 'package:dartcounter/online/catalog.dart';
import 'package:flutter_test/flutter_test.dart';

PublicMode mode(String id,
        {int up = 0,
        int down = 0,
        int created = 0,
        List<String> tags = const [],
        String name = 'Modus'}) =>
    PublicMode(
      id: id,
      name: name,
      description: '',
      tags: tags,
      author: '',
      up: up,
      down: down,
      created: DateTime.fromMillisecondsSinceEpoch(created),
      myVote: 0,
      mine: false,
    );

void main() {
  group('Bewertung', () {
    test('Prozent und Einstufung', () {
      expect(const Rating(0, 0).percent, isNull);
      expect(const Rating(0, 0).label, 'Noch keine Bewertungen');
      expect(const Rating(9, 1).percent, 90);
      expect(const Rating(9, 1).label, 'Positiv');
      expect(const Rating(90, 10).label, 'Sehr positiv');
      expect(const Rating(990, 10).label, 'Äußerst positiv');
      expect(const Rating(3, 1).label, 'Größtenteils positiv');
      expect(const Rating(1, 1).label, 'Ausgeglichen');
      expect(const Rating(1, 3).label, 'Größtenteils negativ');
      expect(const Rating(0, 5).label, 'Negativ');
    });

    test('Wenige Stimmen zählen weniger als viele', () {
      expect(const Rating(95, 5).score, greaterThan(const Rating(3, 0).score));
      expect(const Rating(3, 0).score, greaterThan(const Rating(0, 0).score));
      expect(const Rating(10, 0).score, greaterThan(const Rating(10, 1).score));
    });
  });

  group('Sortieren und Filtern', () {
    final modes = [
      mode('a', up: 3, down: 0, created: 1),
      mode('b', up: 95, down: 5, created: 2),
      mode('c', created: 3, tags: ['Party']),
      mode('d', up: 1, down: 1, created: 4, name: 'Bull Rush'),
    ];

    List<String> ids(List<PublicMode> l) => [for (final m in l) m.id];

    test('Beste Bewertung (Wilson)', () {
      expect(ids(sortModes(modes, CatalogSort.rating)), ['b', 'a', 'd', 'c']);
    });

    test('Zustimmung in Prozent, ohne Stimmen zuletzt', () {
      expect(ids(sortModes(modes, CatalogSort.percent)), ['a', 'b', 'd', 'c']);
    });

    test('Meiste Stimmen und Neueste', () {
      expect(ids(sortModes(modes, CatalogSort.votes)), ['b', 'a', 'd', 'c']);
      expect(ids(sortModes(modes, CatalogSort.newest)), ['d', 'c', 'b', 'a']);
    });

    test('Filter nach Tag und Text', () {
      expect(ids(filterModes(modes, tag: 'party')), ['c']);
      expect(ids(filterModes(modes, query: 'bull')), ['d']);
      expect(ids(filterModes(modes, query: 'PART')), ['c']);
    });
  });

  group('Tags', () {
    test('werden bereinigt', () {
      expect(cleanTags(['#Party', 'party', '  ', ' Zufall  Modus ']),
          ['Party', 'Zufall Modus']);
      expect(cleanTags(List.generate(12, (i) => 't$i')).length, maxTags);
      expect(cleanTags(['x' * 40]).single.length, maxTagLength);
    });

    test('bleiben beim Speichern erhalten', () {
      final m = SavedCustomMode(
        id: '1',
        prompt: 'p',
        rules: CustomRules.fromJson({'name': 'X', 'win': 'false'}),
        createdAt: DateTime(2026),
        tags: const ['Party'],
        publicId: 'abcdefgh1234',
      );
      final back = SavedCustomMode.fromJson(m.toJson());
      expect(back.tags, ['Party']);
      expect(back.publicId, 'abcdefgh1234');
      expect(back.copyWith(publicId: () => null).publicId, isNull);
      expect(back.copyWith(prompt: 'q').tags, ['Party']);
    });

    test('alte Einträge ohne Tags laden', () {
      final back = SavedCustomMode.fromJson({
        'id': '1',
        'prompt': '',
        'rules': {'name': 'X', 'win': 'false'},
        'createdAt': '2026-01-01T00:00:00.000',
      });
      expect(back.tags, isEmpty);
      expect(back.publicId, isNull);
    });
  });
}
