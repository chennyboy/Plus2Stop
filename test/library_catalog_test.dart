import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:plus2stop/library/library.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('Home recents persist across filters, edits, resets and removal', () {
    final tmp = Directory.systemTemp.createTempSync('plus2stop-recents-');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final file = '${tmp.path}/library.sqlite';
    final c = Catalog.open(file);
    final ids = [
      for (int i = 0; i < 28; i++) c.add('${tmp.path}/$i.jpg', '', {}).id,
    ];
    c.filter(query: 'no matches');
    expect(c.visible, isEmpty);
    expect(c.recentImports.map((p) => p.id), ids.reversed.take(24));
    c.saveRecipe(ids[3], {'exposure': 1});
    c.saveRecipe(ids[2], {'exposure': 2});
    c.saveRecipe(ids[3], {'exposure': 3});
    c.rate(ids[2], 4);
    expect(c.recentEdits.map((p) => p.id), [ids[3], ids[2]]);
    c.dispose();
    final reopened = Catalog.open(file);
    addTearDown(reopened.dispose);
    expect(reopened.recentEdits.first.id, ids[3]);
    reopened.saveRecipe(ids[3], {});
    expect(reopened.recentEdits.single.id, ids[2]);
    reopened.removeFromCatalog([ids[2]]);
    expect(reopened.recentEdits, isEmpty);
  });

  late Directory dir;
  late Catalog c;
  late String db;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('plus2stop-catalog-');
    db = p.join(dir.path, '目录', 'catalog.db');
    c = Catalog.open(db);
  });
  tearDown(() {
    c.dispose();
    dir.deleteSync(recursive: true);
  });
  void reopen() {
    c.dispose();
    c = Catalog.open(db);
  }

  Photo add(String name, [String? time]) => c.add(
    p.join(dir.path, name),
    p.join(dir.path, 'thumb.jpg'),
    {'width': 40, 'height': 20, 'camera': 'A Camera', 'taken': ?time},
  );

  test(
    'last import persists; filtered batch undo restores original values and focus',
    () {
      final x = add('one.jpg'), y = add('two.jpg');
      add('three.jpg');
      c.lastImport({x.id, y.id});
      c.lastImport({});
      c.browse(section: LibrarySection.recent);
      reopen();
      expect(c.visible.map((p) => p.id), unorderedEquals([x.id, y.id]));
      c.rate(x.id, 2);
      c.select(y.id);
      c.cull([x.id, y.id], stars: 5);
      c.cull([y.id], flag: 1);
      c.browse(section: LibrarySection.picks);
      expect(c.undoCull(), isTrue);
      expect(c.visible, isEmpty);
      c.browse();
      expect(c.undoCull(), isTrue);
      expect(c.byId(x.id)!.rating, 2);
      expect(c.byId(y.id)!.rating, 0);
      expect(c.current!.id, y.id);
    },
  );

  test(
    'indexed snapshots keep order and immutability across page boundaries',
    () {
      for (int i = 0; i < 525; i++) {
        add('photo-$i.jpg');
      }
      c.orderBy(PhotoSort.name);
      final before = c.visible;
      final selected = [
        for (final i in [0, 255, 256, 513, 514]) before[i].id,
      ];
      expect(c.count(LibrarySection.unrated), 525);
      c.rateMany(selected, 5);
      c.flagMany(selected, 1);
      c.updateThumbnail(before[256].id, 'new.jpg');
      expect(before[256].rating, 0);
      expect(before[256].thumbnail, isNot('new.jpg'));
      expect(() => before[256] = before[0], throwsUnsupportedError);
      expect(c.visible[256].thumbnail, 'new.jpg');
      expect(c.count(LibrarySection.picks), 5);
      expect(c.count(LibrarySection.unrated), 520);
      c.filter(minimum: 5);
      expect(c.visible.map((p) => p.id), selected);
      c.rate(selected[1], 2);
      expect(c.position(selected[1]), -1);
      c.filter(minimum: 0);
      c.orderBy(PhotoSort.rating);
      c.rate(selected[2], 0);
      expect(c.visible.first.rating, 5);
      expect(c.position(selected[2]), greaterThan(3));
    },
  );

  test(
    'smart views are live and auto-advance never skips a filter replacement',
    () {
      final a = add('A.ARW', '2025-05-10'),
          b = add('B.ARW', '2025-05-11'),
          d = add('D.ARW', '2025-05-12');
      c.browse(section: LibrarySection.unrated);
      c.orderBy(PhotoSort.name);
      c.filter(query: 'ext:arw date:2025-05 camera:camera -tag:studio');
      c.saveSearch('Spring');
      c.toggleAdvance();
      c.select(a.id);
      c.cull([a.id], stars: 5);
      expect(c.current!.id, b.id);
      c.cull([b.id], flag: 1);
      expect(c.current!.id, d.id);
      c.browse();
      c.tagMany([d.id], 'studio');
      reopen();
      expect(c.advance, isTrue);
      expect(c.recallSearch('Spring'), isTrue);
      expect(c.visible.single.id, b.id);
      expect(() => c.saveSearch('SPRING'), throwsArgumentError);
      c.browse();
      c.selectAll();
      c.cull(c.selected.map((p) => p.id), stars: 4);
      expect(c.selectionCount, 3);
      c.forgetSearch('Spring');
      reopen();
      expect(c.searches, isEmpty);
    },
  );
  test(
    'batch edits preserve individual crops and relink cannot steal another ID',
    () {
      final a = add('a.jpg'), b = add('b.jpg');
      final album = c.createAlbum('Field');
      c.setMembership(album, [a.id]);
      c.flag(a.id, 1);
      c.tagMany([a.id], 'hike');
      c.saveEach({
        a.id: {'turns': 1, 'exposure': 1},
        b.id: {'turns': 2, 'exposure': 1},
      });
      expect(() => c.relink(a.id, b.path, 'x', {}), throwsStateError);
      final replacement = p.join(dir.path, 'moved.jpg');
      c.relink(a.id, replacement, 'new.jpg', {'width': 40, 'height': 20});
      reopen();
      expect(c.albumSize(album), 1);
      expect(c.byId(a.id)!.flag, 1);
      expect(c.byId(a.id)!.tags, ['hike']);
      expect(c.byId(a.id)!.recipe['turns'], 1);
      expect(c.byId(b.id)!.recipe['turns'], 2);
      expect(c.byId(a.id)!.path, replacement);
      expect(add('a.jpg').id, isNot(a.id));
    },
  );

  test(
    'upserts canonical Unicode paths without touching files or losing edits',
    () {
      final path = p.join(dir.path, "Raúl's 湖.jpg");
      final file = File(path)..writeAsStringSync('original');
      final first = add(p.basename(path));
      final curve = [
        [0.0, 0.0],
        [1.0, 1.0],
      ];
      c.saveRecipe(first.id, {'curve': curve});
      curve[0][0] = 1;
      c.flag(first.id, -1);
      c.rate(first.id, 4);
      c.tagMany([first.id], "  D'Azur  ");
      final album = c.createAlbum('夏');
      c.setMembership(album, [first.id]);
      final alias = p.join(
        dir.path,
        '.',
        Platform.isWindows ? p.basename(path).toUpperCase() : p.basename(path),
      );
      final again = c.add(alias, 'thumb2.jpg', {'width': 80});
      expect(again.id, first.id);
      expect(again.thumbnail, 'thumb2.jpg');
      c.updateThumbnail(first.id, 'preview.jpg');
      reopen();
      final result = c.photos.single;
      expect(result.recipe['curve'][0][0], 0);
      expect(() => result.recipe['curve'][0][0] = 2, throwsUnsupportedError);
      expect(result.metadata, {'width': 80});
      expect(result.rating, 4);
      expect(result.flag, -1);
      expect(result.tags, ["d'azur"]);
      expect(result.thumbnail, 'preview.jpg');
      expect(c.albumSize(album), 1);
      c.removeFromCatalog([result.id]);
      expect(c.albumSize(album), 0);
      expect(c.current, isNull);
      final next = add(p.basename(path));
      expect(next.id, greaterThan(first.id));
      c.updateThumbnail(first.id, 'late.jpg');
      expect(c.current!.thumbnail, next.thumbnail);
      expect(file.readAsStringSync(), 'original');
    },
  );

  test(
    'restores filtered view and active photo, not a stale batch selection',
    () {
      final ids = ['A.jpg', 'B.jpg', 'C.jpg'].map((n) => add(n).id).toList();
      c.rateMany(ids, 4);
      c.flagMany(ids, 1);
      c.browse(section: LibrarySection.picks);
      c.orderBy(PhotoSort.name);
      c.filter(query: 'CAMERA jpg', minimum: 3);
      c.select(ids[1]);
      c.selectAll();
      c.setLayout(tileWidth: 170, fit: true, showInfo: false);
      reopen();
      expect(c.current!.id, ids[1]);
      expect(c.selected.single.id, ids[1]);
      expect(c.section, LibrarySection.picks);
      expect(c.query, 'CAMERA jpg');
      expect(c.minimum, 3);
      expect(c.tileWidth, 170);
      expect(c.fit, isTrue);
      expect(c.showInfo, isFalse);
      expect(c.visible.map((p) => p.id), ids);
      c.flag(ids[1], 0);
      expect(c.current!.id, ids.last);
      c.select(ids[1]);
      expect(c.visible.length, 3);
      expect(c.current!.id, ids[1]);
      expect(c.section, LibrarySection.all);
    },
  );

  test(
    'range is anchored in display order; hidden photos never get batch edits',
    () {
      final ids = ['D', 'C', 'B', 'A'].map((n) => add(n).id).toList();
      c.select(ids[3]);
      c.selectRange(ids[0]);
      expect(c.selectionCount, 4);
      c.selectRange(ids[2]);
      expect(c.selected.map((p) => p.id), [ids[3], ids[2]]);
      c.toggle(ids[2]);
      c.toggle(ids[0]);
      c.filter(query: 'camera');
      c.rate(ids[3], 5);
      c.filter(minimum: 5);
      expect(c.selected.single.id, ids[3]);
      c.filter(query: 'no match at all');
      expect(c.current, isNull);
      expect(c.selected, isEmpty);
      c.browse();
      var notifications = 0;
      c.addListener(() => notifications++);
      c.saveRecipes(ids, {'turns': 1});
      expect(notifications, 1);
      expect(c.count(LibrarySection.edited), 4);
      expect(() => c.rateMany([ids[0], 42], 4), throwsArgumentError);
      expect(() => c.flag(ids[2], 2), throwsRangeError);
      expect(() => c.rate(ids[2], -1), throwsRangeError);
      reopen();
      expect(c.photos.first.rating, 0);
      expect(c.photos.every((p) => p.recipe['turns'] == 1), isTrue);
    },
  );

  test(
    'album constraints, transactional rollback, rename, removal and tags',
    () {
      final a = add('a').id;
      final b = add('b').id;
      final album = c.createAlbum(' One ');
      expect(() => c.createAlbum('ONE'), throwsArgumentError);
      expect(
        () => c.setMembership(album, [a, 999]),
        throwsA(isA<SqliteException>()),
      );
      reopen();
      expect(c.albumSize(album), 0);
      c.setMembership(album, [a, b]);
      c.setMembership(album, [b]);
      c.setMembership(album, [b], remove: true);
      c.renameAlbum(album, 'Two');
      c.browse(album: album);
      c.tagMany([a, b], 'City');
      c.tagMany([a], 'CITY');
      reopen();
      expect(c.visible.single.id, a);
      expect(c.title, 'Two');
      expect(c.tagCounts, {'city': 2});
      c.deleteAlbum(album);
      c.browse(tag: 'city');
      c.tagMany([b], 'city', remove: true);
      expect(c.visible.single.id, a);
      expect(c.photos.length, 2);
      reopen();
      expect(c.albums, isEmpty);
      expect(c.tag, 'city');
      expect(c.tagCounts, {'city': 1});
    },
  );

  test('date ordering keeps unknowns last; searches use plain terms', () {
    final a = add('a', '2024-01-01');
    final b = add('b', '2020-02-03');
    final d = add('100%');
    c.orderBy(PhotoSort.taken);
    expect(c.visible, [a, b, d]);
    c.orderBy(PhotoSort.taken, descending: false);
    expect(c.visible, [b, a, d]);
    c.filter(query: '%');
    expect(c.visible, [d]);
    c.filter(query: '2020   camera');
    expect(c.visible, [b]);
  });
}
