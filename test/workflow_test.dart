import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:plus2stop/jobs.dart';
import 'package:plus2stop/delivery.dart';
import 'package:plus2stop/edits.dart';
import 'package:plus2stop/library/library.dart';
import 'package:plus2stop/engine.dart';
import 'package:plus2stop/sidecar.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final exe = p.absolute('engine', 'target', 'release', 'plus2stop_engine.exe');
  test(
    'shutdown joins active, starting and queued native workers',
    () async {
      final hot = ImageWorker(path: exe);
      final starting = ImageWorker(path: exe);
      final request = {'op': 'identify', 'path': exe};
      await hot.request(request);
      expect(hot.running, isTrue);
      final responses = [
        for (final worker in [hot, starting])
          for (int i = 0; i < 3; i++)
            expectLater(worker.request(request), throwsStateError),
      ];
      await Future<void>.value();
      await ImageWorker.stopAll();
      await Future.wait(responses);
      await ImageWorker.stopAll();
      expect(hot.running || starting.running, isFalse);
      await expectLater(hot.request(request), throwsStateError);
    },
    skip: File(exe).existsSync() ? false : 'Build release engine first',
  );
  test(
    '0.4 catalog and delivery require explicit source review',
    () async {
      final dir = Directory.systemTemp.createTempSync('lf-migration-');
      final db = p.join(dir.path, 'library.sqlite');
      final file = File(p.join(dir.path, 'original.png'))
        ..writeAsBytesSync(
          base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
          ),
        );
      final first = Catalog.open(db);
      final id = first.add(file.path, 'cached.jpg', {
        'width': 1,
        'height': 1,
      }).id;
      first.rate(id, 4);
      first.saveRecipe(id, {'exposure': 1});
      first.dispose();
      final c = Catalog.open(db);
      final book = EditBook.open(p.join(dir.path, 'history.sqlite'));
      final spec = ExportSpec(dir.path);
      ExportQueue(book.db).dispose();
      book.db.execute('INSERT INTO exports VALUES(1,?,?,?,1,?,?)', [
        file.path,
        '{"exposure":1}',
        jsonEncode({...spec.json}..remove('profile')),
        'waiting',
        '',
      ]);
      final queue = ExportQueue(book.db, engine: exe);
      final jobs = PhotoJobs(
        c,
        Directory(p.join(dir.path, 'cache')),
        engine: exe,
      );
      addTearDown(() {
        jobs.dispose();
        queue.dispose();
        book.dispose();
        c.dispose();
        dir.deleteSync(recursive: true);
      });
      final old = c.current!;
      await jobs.repairPreviews();
      expect(c.current!.thumbnail, 'cached.jpg');
      expect(queue.previous!.profile, 'srgb');
      expect(queue.failed, 1);
      expect(queue.pending, 0);
      expect(() => queue.add(c.selected, spec), throwsFormatException);
      await expectLater(Sidecar.inspect(old), throwsFormatException);
      await expectLater(jobs.relink(old, file.path), throwsFormatException);
      final verified = await jobs.relink(old, file.path, trustCurrent: true);
      expect(verified.digest, hasLength(64));
      expect(verified.rating, 4);
      expect(verified.recipe, {'exposure': 1});
      queue.retry(queue.entries.first);
      expect(queue.pending, 0);
      queue.add(c.selected, spec);
      await queue.idle;
      expect(
        queue.entries.last.stage,
        Stage.finished,
        reason: queue.entries.last.note,
      );
      expect(
        dir.listSync().whereType<File>().where((f) => f.path.endsWith('.jpg')),
        hasLength(1),
      );
    },
    skip: File(exe).existsSync() ? false : 'Build release engine first',
  );
  test(
    'actual native import, recovery, preview, persistence and collision-safe exports',
    () async {
      final dir = Directory.systemTemp.createTempSync('plus2stop-');
      final db = p.join(dir.path, 'library.db');
      final source = File(p.join(dir.path, 'Vallée 水.png'));
      final rec = ui.PictureRecorder();
      ui.Canvas(rec).drawColor(const ui.Color(0xff526674), ui.BlendMode.src);
      final picture = rec.endRecording();
      final image = await picture.toImage(64, 32);
      final bytes = (await image.toByteData(
        format: ui.ImageByteFormat.png,
      ))!.buffer.asUint8List();
      image.dispose();
      picture.dispose();
      await source.writeAsBytes(bytes);
      final bad = File(p.join(dir.path, 'broken.jpg'))
        ..writeAsStringSync('not a photo');
      final catalog = Catalog.open(db);
      final jobs = PhotoJobs(
        catalog,
        Directory(p.join(dir.path, 'cache')),
        engine: exe,
      );
      final worker = ImageWorker(
        path: exe,
        idleTimeout: const Duration(milliseconds: 50),
      );
      final book = EditBook.open(p.join(dir.path, 'book.db'));
      var queue = ExportQueue(book.db, engine: exe);
      try {
        final params = {'op': 'render', 'path': source.path, 'size': 64};
        final burst = await Future.wait(
          List.generate(8, (_) => worker.request(params)),
        );
        expect(burst.last.width, 64);
        await Future<void>.delayed(const Duration(milliseconds: 110));
        expect(worker.running, isFalse);
        expect((await worker.request(params)).data, burst.first.data);
        final photo = (await jobs.import([
          bad.path,
          source.path,
          source.path,
        ]))!;
        expect(jobs.progress.errors.length, 1);
        expect(catalog.photos.length, 1);
        expect(photo.metadata['width'], 64);
        expect(File(photo.thumbnail).lengthSync(), greaterThan(100));
        final result = await worker.request({
          'op': 'render',
          'path': source.path,
          'size': 32,
        });
        expect(result.data.length, 32 * 16 * 4);
        expect(result.histogram[0].reduce((a, b) => a + b), 512);
        final recipe = {'exposure': 1.0, 'turns': 1};
        catalog.saveRecipe(photo.id, recipe);
        final changed = await worker.request({
          'op': 'render',
          'path': source.path,
          'size': 32,
          'recipe': recipe,
        });
        expect(changed.width, 16);
        expect(changed.data.first, greaterThan(result.data.first));
        for (final ext in ['png', 'jpg', 'tiff']) {
          queue.add(
            catalog.selected,
            ExportSpec(dir.path, extension: ext, suffix: ''),
          );
          await queue.idle;
          final output = queue.entries.last;
          expect(output.stage, Stage.finished, reason: output.note);
          expect(output.note, isNot(source.path));
          final reopened = await worker.request({
            'op': 'thumb',
            'path': output.note,
          });
          expect([reopened.width, reopened.height], [32, 64]);
        }
        queue.clear();
        queue.pause(true);
        queue.add(
          catalog.selected,
          ExportSpec(dir.path, number: true, size: 21, profile: 'p3'),
        );
        queue.add(
          catalog.selected,
          ExportSpec(dir.path, extension: 'png', suffix: '', skip: true),
        );
        queue.add(catalog.selected, ExportSpec(dir.path));
        queue.cancel(queue.entries.last);
        queue.dispose();
        catalog.saveRecipe(photo.id, {});
        queue = ExportQueue(book.db, engine: exe);
        expect(queue.paused, isTrue);
        expect(queue.pending, 2);
        expect(queue.entries.first.spec.profile, 'p3');
        expect(queue.entries.last.spec.profile, 'srgb');
        queue.pause(false);
        await queue.idle;
        expect(queue.entries.map((j) => j.stage), [
          Stage.finished,
          Stage.skipped,
          Stage.cancelled,
        ]);
        final delivered = queue.entries.first.note;
        expect(p.basename(delivered), startsWith('001-'));
        final snapshot = await worker.request({
          'op': 'thumb',
          'path': delivered,
        });
        expect([snapshot.width, snapshot.height], [11, 21]);
        expect(snapshot.info['color'], 'RGB ICC');
        book.db.execute("UPDATE exports SET state='rendering' WHERE seq=1");
        queue.dispose();
        queue = ExportQueue(book.db, engine: exe);
        expect(queue.failed, 3);
        queue.retry(queue.entries.first);
        await queue.idle;
        expect(queue.entries.first.stage, Stage.finished);
        expect(queue.entries.first.note, isNot(delivered));
        catalog.saveRecipe(photo.id, recipe);
        expect(await source.readAsBytes(), bytes);
        // Recover an interrupted preview update from the catalog on startup.
        await jobs.repairPreviews();
        final updated = catalog.byId(photo.id)!;
        expect(updated.thumbnail, isNot(photo.thumbnail));
        await File(updated.thumbnail).delete();
        await jobs.repairPreviews();
        expect(File(updated.thumbnail).existsSync(), isTrue);
        expect(photo.digest, hasLength(64));
        // A decodable image, even at the exact saved path with the same
        // dimensions, must never inherit this photo's history or queued edits.
        queue.pause(true);
        queue.add(catalog.selected, ExportSpec(dir.path, suffix: '-guard'));
        queue.dispose();
        queue = ExportQueue(book.db, engine: exe);
        final moved = await source.rename(p.join(dir.path, 'relocated.png'));
        final replacement = File(source.path)..writeAsBytesSync([...bytes, 0]);
        expect(
          (await worker.request({
            'op': 'thumb',
            'path': replacement.path,
          })).width,
          64,
        );
        await expectLater(
          jobs.relink(catalog.current!, replacement.path),
          throwsFormatException,
        );
        expect(await jobs.import([replacement.path]), isNull);
        expect(jobs.progress.errors.single, contains('differ'));
        queue.pause(false);
        await queue.idle;
        expect(queue.entries.last.stage, Stage.failed);
        expect(queue.entries.last.note, contains('differ'));
        expect(
          File(p.join(dir.path, 'Vallée 水-guard.jpg')).existsSync(),
          false,
        );
        await replacement.delete();
        await expectLater(
          jobs.relink(catalog.current!, bad.path),
          throwsFormatException,
        );
        expect(catalog.current!.path, source.path);
        final relinked = await jobs.relink(catalog.current!, moved.path);
        expect(relinked.id, photo.id);
        expect(await moved.readAsBytes(), bytes);
        final restored = Catalog.open(db);
        expect(restored.current!.path, moved.path);
        expect(restored.photos.single.recipe, recipe);
        restored.dispose();
      } finally {
        queue.dispose();
        book.dispose();
        worker.dispose();
        jobs.dispose();
        catalog.dispose();
        await dir.delete(recursive: true);
      }
    },
    skip: File(exe).existsSync() ? false : 'Build release engine first',
  );
}
