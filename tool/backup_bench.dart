import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:plus2stop/backup.dart';
import 'package:plus2stop/delivery.dart';
import 'package:plus2stop/edits.dart';
import 'package:plus2stop/library/catalog.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('50k-photo catalog snapshot and copy, including 5k edits', () async {
    final dir = Directory.systemTemp.createTempSync('lf-recovery-bench-');
    final library = p.join(dir.path, 'library.sqlite');
    Catalog.open(library).dispose();
    final db = sqlite3.open(library);
    db.execute(
      '''WITH RECURSIVE numbers(n) AS (VALUES(1) UNION ALL SELECT n+1 FROM numbers WHERE n<50000)
      INSERT INTO photos(path_key,path,thumbnail,metadata,recipe,rating)
      SELECT 'shoot/'||n||'.arw','Shoot/'||n||'.ARW','thumb.jpg','{"camera":"Sony","iso":"200"}',
        CASE WHEN n%10=0 THEN '{"exposure":0.8}' ELSE '{}' END,n%6 FROM numbers''',
    );
    db.dispose();
    final catalog = Catalog.open(library);
    final book = EditBook.open(p.join(dir.path, 'history.sqlite'));
    final queue = ExportQueue(book.db);
    addTearDown(() {
      queue.dispose();
      book.dispose();
      catalog.dispose();
      dir.deleteSync(recursive: true);
    });
    final vault = Vault(dir.path);
    book.batch(() {
      for (final photo in catalog.photos.where((e) => e.edited)) {
        History(book, photo.id, {}).add('Exposure', photo.recipe);
      }
    });
    final watch = Stopwatch()..start();
    final task = vault.save(catalog, book);
    final blocking = watch.elapsedMilliseconds;
    final backup = await task;
    final elapsed = watch.elapsedMilliseconds;
    watch.reset();
    final restored = await vault.restore(backup);
    final copy = watch.elapsedMilliseconds;
    final reopened = Catalog.open(p.join(restored.path, 'library.sqlite'));
    try {
      expect(reopened.photos, hasLength(50000));
      expect(reopened.count(LibrarySection.edited), 5000);
    } finally {
      reopened.dispose();
    }
    stdout.writeln(
      '50k/5k: sync $blocking ms, sealed $elapsed ms, verified restore $copy ms, with reopen ${watch.elapsedMilliseconds} ms',
    );
  });
}
