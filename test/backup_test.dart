import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:plus2stop/backup.dart';
import 'package:plus2stop/delivery.dart';
import 'package:plus2stop/edits.dart';
import 'package:plus2stop/library/catalog.dart';
import 'package:path/path.dart' as p;

void main() {
  test('catalog selection preserves legacy data and honors explicit homes', () {
    final dir = Directory.systemTemp.createTempSync('plus2stop-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final env = {'LOCALAPPDATA': dir.path};
    final legacy = p.join(dir.path, 'LumaForge');
    final current = p.join(dir.path, 'Plus2Stop');
    expect(
      Vault.defaultHome({'HOME': dir.path}),
      p.join(dir.path, 'Library', 'Application Support', 'Plus2Stop'),
    );
    expect(Vault.defaultHome(env), current);
    Directory(legacy).createSync();
    expect(Vault.defaultHome(env), legacy);
    Directory(current).createSync();
    expect(Vault.defaultHome(env), current);
    env['LUMAFORGE_HOME'] = 'legacy-override';
    expect(Vault.defaultHome(env), 'legacy-override');
    env['PLUS2STOP_HOME'] = 'override';
    expect(Vault.defaultHome(env), 'override');
  });
  test(
    'live WAL snapshot restores both stores into a fresh reversible catalog',
    () async {
      final dir = Directory.systemTemp.createTempSync('lf-backup-');
      final vault = Vault(dir.path);
      final c = Catalog.open(p.join(dir.path, 'library.sqlite'));
      final book = EditBook.open(p.join(dir.path, 'history.sqlite'));
      final queue = ExportQueue(book.db)..pause(true);
      addTearDown(() {
        queue.dispose();
        book.dispose();
        c.dispose();
        dir.deleteSync(recursive: true);
      });
      final id = c.add(p.join(dir.path, 'ref.ARW'), 'stale.jpg', {
        'sha256': 'a' * 64,
      }).id;
      c.rate(id, 5);
      c.tagMany([id], 'forest');
      c.saveSearch('Trip');
      final album = c.createAlbum('Prints');
      c.setMembership(album, [id]);
      const edit = {'temperature': 18};
      History(book, id, {}).add('WB', edit);
      book.save(id, 'Warm', edit);
      c.saveRecipe(id, edit);
      queue.add(c.selected, ExportSpec(dir.path));
      final backup = await vault.save(c, book);
      expect(vault.recent.single.path, backup.path);
      File(
        p.join(backup.path, 'Plus2Stop-backup.json'),
      ).renameSync(p.join(backup.path, 'LumaForge-backup.json'));
      expect(vault.recent.single.path, backup.path);
      c.rate(id, 2);
      book.remove(id, 'Warm');
      queue.clear();
      final restored = await vault.restore(backup);
      expect(vault.active, dir.path);
      vault.activate(restored.path, previous: dir.path);
      final copy = Catalog.open(p.join(vault.active, 'library.sqlite'));
      final history = EditBook.open(p.join(vault.active, 'history.sqlite'));
      final tasks = ExportQueue(history.db);
      try {
        expect(copy.current!.rating, 5);
        expect(copy.current!.tags, ['forest']);
        expect(copy.current!.recipe, edit);
        expect(copy.current!.digest, 'a' * 64);
        expect(copy.current!.thumbnail, startsWith(restored.path));
        expect(copy.albumSize(album), 1);
        expect(copy.searches, ['Trip']);
        expect(history.versions(id).single.name, 'Warm');
        expect(history.history(id).last.recipe, edit);
        expect(tasks.paused, true);
        expect(tasks.entries.single.digest, 'a' * 64);
      } finally {
        tasks.dispose();
        history.dispose();
        copy.dispose();
      }
      expect(c.current!.rating, 2);
      expect(vault.previous, dir.path);
      vault.activate(vault.previous!, previous: restored.path);
      expect(vault.active, dir.path);
      File(p.join(backup.path, 'history.sqlite')).writeAsStringSync('broken');
      await expectLater(vault.restore(backup), throwsFormatException);
      expect(vault.active, dir.path);
      expect(c.current!.rating, 2);
      expect(
        dir.listSync().whereType<Directory>().where(
          (d) => p.basename(d.path).startsWith('Recovered-'),
        ),
        hasLength(1),
      );
    },
  );
  test(
    'a missing database or invalid pointer never silently creates an empty catalog',
    () {
      final dir = Directory.systemTemp.createTempSync('lf-missing-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final vault = Vault(dir.path);
      File(p.join(dir.path, 'history.sqlite')).createSync();
      expect(() => vault.active, throwsStateError);
      File(
        p.join(dir.path, 'active-catalog.json'),
      ).writeAsStringSync('{"active":"../elsewhere"}');
      expect(() => vault.active, throwsFormatException);
    },
  );
}
