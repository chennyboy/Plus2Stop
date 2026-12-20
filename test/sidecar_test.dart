import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plus2stop/library/catalog.dart';
import 'package:plus2stop/sidecar.dart';
import 'package:plus2stop/looks/catalog.dart';

void main() {
  test(
    'portable exchange preserves conflicts, validates identity, recovers previous revision',
    () async {
      final dir = Directory.systemTemp.createTempSync('lf-exchange-');
      final catalog = Catalog.open(':memory:');
      addTearDown(() {
        catalog.dispose();
        dir.deleteSync(recursive: true);
      });
      final file = File('${dir.path}/春.jpg')..writeAsStringSync('original');
      final metadata = {
        'sha256': sha256.convert(file.readAsBytesSync()).toString(),
      };
      final id = catalog.add(file.path, '', metadata).id;
      Photo current() => catalog.byId(id)!;
      catalog.rate(id, 4);
      catalog.tagMany([id], 'Fauna');
      catalog.saveRecipe(id, {
        'exposure': 1.25,
        'look': findById('silver')!.snapshot(63),
        'masks': [
          {
            'type': 'brush',
            'points': [
              [.5, .5],
            ],
          },
        ],
      });
      final empty = await Sidecar.inspect(current());
      await empty.write(current());
      final first = await Sidecar.inspect(current());
      expect(first.data, Sidecar.capture(current()));
      catalog.rate(id, 5);
      await expectLater(empty.write(current()), throwsStateError);
      await expectLater(first.write(current()), throwsStateError);
      await first.write(current(), replace: true);
      await expectLater(
        first.write(current(), replace: true),
        throwsStateError,
      );
      final next = await Sidecar.inspect(current());
      expect(next.data!['rating'], 5);
      expect(next.backup, first.data);
      final restored = catalog.restoreSettings(id, next.backup!);
      expect(restored.rating, 4);
      expect(restored.tags, ['fauna']);
      expect(catalog.current!.recipe['exposure'], 1.25);
      final renamed = file.copySync('${dir.path}/other.jpg');
      final other = catalog.add(renamed.path, '', metadata);
      first.file.copySync(Sidecar.beside(other).path);
      expect((await Sidecar.inspect(other)).data, next.data);
      renamed.writeAsStringSync('modified');
      await expectLater(Sidecar.inspect(other), throwsFormatException);
      final changed = catalog.add('${dir.path}/changed.jpg', '', {
        'sha256': sha256.convert(renamed.readAsBytesSync()).toString(),
      });
      renamed.copySync(changed.path);
      next.file.copySync(Sidecar.beside(changed).path);
      expect((await Sidecar.inspect(changed)).error, contains('different'));
      next.file.writeAsStringSync('{');
      final broken = await Sidecar.inspect(current());
      expect(broken.data, isNull);
      expect(broken.backup, first.data);
      await expectLater(
        broken.write(current(), replace: true),
        throwsStateError,
      );
      expect(file.readAsStringSync(), 'original');
    },
  );
  test('legacy portable edits keep their conflict and backup chain', () async {
    final dir = Directory.systemTemp.createTempSync('plus2stop-');
    final catalog = Catalog.open(':memory:');
    addTearDown(() {
      catalog.dispose();
      dir.deleteSync(recursive: true);
    });
    final source = File('${dir.path}/example.jpg')
      ..writeAsStringSync('original');
    final photo = catalog.add(source.path, '', {
      'sha256': sha256.convert(source.readAsBytesSync()).toString(),
    });
    final fresh = await Sidecar.inspect(photo);
    expect(fresh.file.path, endsWith('.plus2stop.json'));
    await fresh.write(photo);
    final doc = jsonDecode(fresh.file.readAsStringSync());
    expect(doc['format'], 'Plus2Stop');
    doc['format'] = 'LumaForge';
    final old = fresh.file.renameSync('${source.path}.lumaforge.json');
    old.writeAsStringSync(jsonEncode(doc));
    final legacy = await Sidecar.inspect(photo);
    expect(legacy.data, Sidecar.capture(photo));
    await legacy.write(photo, replace: true);
    expect(jsonDecode(old.readAsStringSync())['format'], 'LumaForge');
    expect((await Sidecar.inspect(photo)).backup, legacy.data);
    expect(fresh.file.existsSync(), isFalse);
  });
  test('invalid nested edits are rejected before entering the catalog', () {
    for (final r in [
      {
        'crop': [0, 1, 1, 0],
      },
      {
        'lum': [12],
      },
      {'exposure': double.infinity},
      {
        'masks': [
          {
            'type': 'linear',
            'points': [
              [1],
            ],
          },
        ],
      },
      {'turns': 2.5},
    ]) {
      expect(
        () =>
            Sidecar.validate({'rating': 0, 'flag': 0, 'tags': [], 'recipe': r}),
        throwsFormatException,
      );
    }
  });
}
