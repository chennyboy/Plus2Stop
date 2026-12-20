import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:plus2stop/engine.dart';
import 'package:plus2stop/looks/catalog.dart';

// One native worker. Originals are read only, proof paths stay under local/.
Future<void> main(List<String> args) async {
  final worker = await Process.start(
    'engine/target/release/${ImageWorker.binaryName}',
    [],
  );
  final stream = EngineStream(worker.stdout);
  worker.stderr.listen(stderr.add);
  Future<Uint8List> request(
    String photo,
    String op,
    int edge,
    Map settings,
  ) async {
    worker.stdin.writeln(
      jsonEncode({
        'op': op,
        'path': File(photo).absolute.path,
        'size': edge,
        'recipe': settings,
      }),
    );
    await worker.stdin.flush();
    final response = await stream.read();
    if (response.info['error'] != null) throw StateError('${response.info}');
    return response.data;
  }

  try {
    for (final photo in args) {
      final folder = Directory(
        'local/proofs/${File(photo).uri.pathSegments.last}',
      )..createSync(recursive: true);
      final stats = StringBuffer('id,name,group,blackPct,whitePct,delta\n');
      final base = await request(photo, 'render', 256, {});
      final variants = <String, Uint8List>{};
      for (final l in builtIns) {
        final recipe = {'look': l.snapshot()};
        final data = await request(photo, 'render', 256, recipe);
        int black = 0, white = 0, diff = 0;
        for (int i = 0; i < data.length; i += 4) {
          if (l.group == mono &&
              (data[i] != data[i + 1] || data[i] != data[i + 2])) {
            throw StateError('Tint in ${l.name}');
          }
          if (data[i] < 3 && data[i + 1] < 3 && data[i + 2] < 3) black++;
          if (data[i] > 252 && data[i + 1] > 252 && data[i + 2] > 252) white++;
          for (int j = 0; j < 3; j++) {
            diff += (data[i + j] - base[i + j]).abs();
          }
        }
        variants[l.id] = data;
        final pixels = data.length ~/ 4;
        stats.writeln(
          '${l.id},${l.name},${l.group},${100 * black / pixels},${100 * white / pixels},${diff / pixels / 3}',
        );
        await File(
          '${folder.path}/${l.id}.jpg',
        ).writeAsBytes(await request(photo, 'thumb', 420, recipe));
      }
      final distances = StringBuffer('a,b,delta\n');
      for (int a = 0; a < builtIns.length; a++) {
        final x = builtIns[a].id, first = variants[x]!;
        for (final other in builtIns.skip(a + 1)) {
          final second = variants[other.id]!;
          var total = 0;
          for (int i = 0; i < first.length; i += 52) {
            for (int j = 0; j < 3; j++) {
              total += (first[i + j] - second[i + j]).abs();
            }
          }
          distances.writeln(
            '$x,${other.id},${total / (first.length / 52).ceil() / 3}',
          );
        }
      }
      await File('${folder.path}/stats.csv').writeAsString(stats.toString());
      await File(
        '${folder.path}/distance.csv',
      ).writeAsString(distances.toString());
      for (final amount in [0, 50, 100]) {
        final recipe = {'look': findById('silver')!.snapshot(amount)};
        await File(
          '${folder.path}/amount-$amount.jpg',
        ).writeAsBytes(await request(photo, 'thumb', 840, recipe));
      }
      stdout.writeln(
        '${folder.path}: ${builtIns.length} rendered; all monochromes neutral',
      );
    }
  } finally {
    await worker.stdin.close();
    await worker.exitCode;
    await stream.cancel();
  }
}
