// flutter test --no-pub -r expanded tool/catalog_bench.dart
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:plus2stop/library/catalog.dart';

void main() {
  test(
    '50k synthetic shoot: selection, rating and thumbnail refresh',
    () {
      final root = Directory.systemTemp.createTempSync('lf-scale-');
      final file = '${root.path}/bench.db';
      Catalog.open(file).dispose();
      final db = sqlite3.open(file);
      db.execute(
        '''WITH RECURSIVE seq(i) AS (VALUES(1) UNION ALL SELECT i+1 FROM seq WHERE i<50000)
    INSERT INTO photos(path_key,path,thumbnail,metadata) SELECT 'key'||i,'D:/Shoot/'||i||'.ARW','thumb','{"camera":"ILCE-6000","taken":"2025-01-12T12:33:00","width":6000,"height":4000}' FROM seq;''',
      );
      db.dispose();
      final timer = Stopwatch()..start();
      final c = Catalog.open(file);
      try {
        expect(c.visible.length, 50000);
        stdout.writeln('open 50k records ${timer.elapsedMilliseconds} ms');
        c.orderBy(PhotoSort.name);
        final ids = [for (var i = 0; i < 44; i++) c.visible[43000 + i].id];
        void bench(String name, void Function(int id) op) {
          final times = <int>[];
          for (final id in ids) {
            timer.reset();
            op(id);
            final count = c.visible.length;
            times.add(timer.elapsedMicroseconds);
            expect(count, 50000);
          }
          final sample = times.skip(4).toList()..sort();
          stdout.writeln(
            '$name n=40 median ${sample[20]} us p95 ${sample[37]} us',
          );
        }

        bench('select', c.select);
        bench('rate + count', (id) {
          c.rate(id, 4);
          c.count(LibrarySection.unrated);
        });
        bench('thumbnail', (id) => c.updateThumbnail(id, '$id.jpg'));
        c.filter(minimum: 4);
        expect(c.visible.length, 44);
      } finally {
        c.dispose();
        root.deleteSync(recursive: true);
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
