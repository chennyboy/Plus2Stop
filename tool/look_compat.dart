// Compare two local worker builds. Uses stdout only; no catalog or edited originals.
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:plus2stop/engine.dart';
import 'package:plus2stop/looks/catalog.dart';

Future<void> main(List<String> args) async {
  if (args.length < 3) {
    throw ArgumentError(
      'Usage: dart tool/look_compat.dart old.exe new.exe photos...',
    );
  }
  final recipes = [
    {},
    {
      'temperature': 22,
      'tint': 4,
      'highlights': -24,
      'blacks': -12,
      'contrast': 9,
      'vibrance': 14,
      'vignette': 18,
    },
    {'saturation': -100, 'clarity': 23, 'grain': 12, 'exposure': .27},
    {
      'turns': 1,
      'crop': [.16, .17, .79, .8],
      'angle': 2,
      'horizontal': 9,
      'distortion': -11,
      'temperature': 8,
      'tint': -6,
      'sat': [2, 6, -3, 0, 0, -4, 9, 0],
      'chroma': 21,
      'clarity': 16,
      'red': [
        [0, 0],
        [.5, .56],
        [1, 1],
      ],
      'masks': [
        {'type': 'linear', 'exposure': .16},
      ],
    },
  ];
  final prior = <String>[];
  for (var build = 0; build < 2; build++) {
    final worker = await Process.start(args[build], []);
    final stream = EngineStream(worker.stdout);
    worker.stderr.listen(stderr.add);
    var i = 0;
    try {
      for (final path in args.skip(2)) {
        final file = File(path);
        final digest = (await sha256.bind(file.openRead()).single).toString();
        Future<String> render(
          Map recipe, {
          int size = 1024,
          String op = 'render',
        }) async {
          worker.stdin.writeln(
            jsonEncode({
              'path': file.absolute.path,
              'expected': digest,
              'size': size,
              'op': op,
              'recipe': recipe,
            }),
          );
          await worker.stdin.flush();
          final reply = await stream.read();
          if (reply.info['error'] != null || reply.data.isEmpty) {
            throw StateError('${reply.info}');
          }
          return sha256.convert(reply.data).toString();
        }

        for (final recipe in recipes) {
          final hash = await render(recipe);
          if (build == 0) {
            prior.add(hash);
          } else {
            if (hash != prior[i]) throw StateError('Legacy edit $i changed');
            if (await render({
                  ...recipe,
                  'look': findById('silver')!.snapshot(0),
                }) !=
                hash) {
              throw StateError('Non-identity at zero: $i');
            }
            final print = {
              ...recipe,
              'look': findById('hard-noir')!.snapshot(76),
            };
            if (await render(print, op: 'proof', size: 224) !=
                await render(print, size: 224)) {
              throw StateError('Proof mismatch: $i');
            }
            if (await render(recipe) != hash) {
              throw StateError('Remove mismatch: $i');
            }
          }
          i++;
        }
        if (build == 1) {
          stdout.writeln(
            '${file.uri.pathSegments.last}: ${recipes.length} matches (legacy, zero, proof, remove)',
          );
        }
      }
    } finally {
      await worker.stdin.close();
      await worker.exitCode;
      await stream.cancel();
    }
  }
}
