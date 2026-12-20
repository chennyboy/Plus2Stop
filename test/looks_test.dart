import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:plus2stop/edits.dart';
import 'package:plus2stop/looks/catalog.dart';
import 'package:plus2stop/sync.dart' show Transfer;
import 'package:plus2stop/sidecar.dart';

void main() {
  const base = <String, dynamic>{
    'crop': [.1, .2, .9, .8],
    'vertical': 3,
    'angle': 1,
    'distortion': 6,
    'exposure': -.36,
    'temperature': 7,
    'tint': 4,
    'masks': [
      {'type': 'linear', 'exposure': 1},
    ],
  };
  final silver = findById('silver')!, gold = findById('golden-hour')!;
  void validate(Recipe r) =>
      Sidecar.validate({'recipe': r, 'rating': 0, 'flag': 0, 'tags': []});
  test('versioned, distinct creative data and indexed search', () {
    expect(groups().keys.first, mono);
    expect(groups().values.map((g) => g.length), [
      16,
      12,
      12,
      10,
      10,
      8,
      8,
      8,
      8,
      8,
    ]);
    expect(builtIns.map((l) => l.id).toSet(), hasLength(100));
    expect(builtIns.map((l) => l.name.toLowerCase()).toSet(), hasLength(100));
    expect(builtIns.map((l) => jsonEncode(l.settings)).toSet(), hasLength(100));
    for (final l in builtIns) {
      expect(l.tags, isNotEmpty);
      expect(findById(l.id), same(l));
      validate(previewLook(base, l));
      if (l.group == mono) {
        expect(l.settings.containsKey('mono'), isTrue);
        expect(
          l.settings.keys.toSet().intersection({'red', 'green', 'blue'}),
          isEmpty,
        );
      }
    }
    expect(search('b&w'), hasLength(16));
    expect(search('travel & street'), hasLength(8));
    expect(search('GrAyScAle silver'), contains(silver));
    for (final name in [
      'Silver print',
      'Alpine air',
      'Golden hour',
      'Nocturne',
      'Quiet film',
      'Porcelain',
    ]) {
      expect(search(name).map((l) => l.name), contains(name));
    }
  });
  test(
    'old styles, name collisions, full versions and preferences survive upgrade and restart',
    () {
      final dir = Directory.systemTemp.createTempSync('lf-upgrade');
      final path = '${dir.path}/history.sqlite';
      var book = EditBook.open(path);
      addTearDown(() {
        book.dispose();
        dir.deleteSync(recursive: true);
      });
      book.db.execute('DROP TABLE look_preferences');
      book.db.execute('INSERT INTO styles VALUES(?,?)', [
        'Hard Noir',
        jsonEncode({'contrast': 9}),
      ]);
      book.save(1, 'Legacy', base);
      History(book, 1, base);
      book.dispose();
      book = EditBook.open(path);
      expect(book.lastGroup, mono);
      expect(book.customLooks.single.id, 'user:Hard Noir');
      expect(book.customLooks.single.settings, {'contrast': 9});
      expect(() => book.save(null, ' hard noir ', base), throwsStateError);
      book.lastGroup = golden;
      book.star(silver.id);
      book.star('user:Hard Noir');
      book.used(gold.id);
      book.used(silver.id);
      book.used(gold.id);
      final data = applyLook(base, silver, 42);
      book.save(1, 'Print', data);
      book.save(null, 'My Silver', data);
      book.dispose();
      book = EditBook.open(path);
      expect(book.lastGroup, golden);
      expect(book.favoriteIds, [silver.id, 'user:Hard Noir']);
      expect(book.recentIds, [gold.id, silver.id]);
      expect(book.history(1).last.recipe, base);
      expect(book.versions(1).last.recipe, base);
      expect(book.versions(1).first.recipe, data);
      final saved = book.customLooks.last;
      expect(saved.amount, 42);
      expect(saved.settings, silver.settings);
      expect(removeLook(applyLook({'exposure': 2}, saved)), {'exposure': 2});
    },
  );
  test(
    'replacing and removing a look keeps later corrections; one-step selective sync undo',
    () {
      final book = EditBook.open(':memory:');
      addTearDown(book.dispose);
      final a = applyLook(base, silver);
      final b = applyLook(a, gold);
      expect(b, previewLook(base, gold));
      expect(removeLook({...b, 'exposure': 1}), {...base, 'exposure': 1});
      expect(setAmount(b, -2)['look']['amount'], 0);
      expect(setAmount(b, 101)['look']['amount'], 100);
      for (int i = 0; i < 3; i++) {
        final old = {...base, 'exposure': i, 'temperature': i * 8};
        final h = History(book, i, old);
        final result = const Transfer({'look'}).apply(a, old);
        expect(removeLook(result), old);
        h.add('Print', result);
        expect(h.value['look'], a['look']);
        h.index--;
        expect(h.value, old);
      }
      for (final invalid in [
        {'version': 2},
        {'amount': 101},
        {
          'settings': {'look': a['look']},
        },
        {
          'settings': {
            'mono': [3, 4, 5],
          },
        },
        {'settings': base},
      ]) {
        expect(
          () => validate({
            'look': {...silver.snapshot(), ...invalid},
          }),
          throwsFormatException,
        );
      }
    },
  );
}
