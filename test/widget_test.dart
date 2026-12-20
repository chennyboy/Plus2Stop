import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:plus2stop/engine.dart';

void main() {
  test(
    'joins fragmented UTF-8, binary payloads with line breaks, and following packet',
    () async {
      final data = [
        ...utf8.encode('{"camera":"München","bytes":4}\n'),
        0,
        10,
        255,
        17,
        ...utf8.encode('{"width":345}\r\n'),
      ];
      for (final chunk in [1, 4, 15, 128]) {
        final stream = EngineStream(
          Stream.fromIterable([
            for (int i = 0; i < data.length; i += chunk)
              data.sublist(i, (i + chunk).clamp(0, data.length)),
          ]),
        );
        final frame = await stream.read();
        expect(frame.data, [0, 10, 255, 17]);
        expect(frame.info['camera'], 'München');
        expect((await stream.read()).width, 345);
        await stream.cancel();
      }
    },
  );
  test('rejects out of bounds frame lengths before allocation', () async {
    final stream = EngineStream(
      Stream.value(utf8.encode('{"bytes":8000000000}\n')),
    );
    await expectLater(stream.read(), throwsFormatException);
  });
  test(
    'superseded drag states are skipped, cancelled images never shown',
    () async {
      final calls = <int>[];
      final shown = <int>[];
      final freed = <int>[];
      final gate = Completer<void>();
      final done = Completer<void>();
      final queue = LatestFrame<int>(
        (job) async {
          calls.add(job['n']);
          await gate.future;
          return job['n'];
        },
        (n, _) {
          shown.add(n);
          done.complete();
        },
        (e) => fail('$e'),
        freed.add,
      );
      queue.submit({'n': 1});
      queue.invalidate();
      for (var i = 2; i <= 100; i++) {
        queue.submit({'n': i});
      }
      gate.complete();
      await done.future;
      expect(calls, [1, 100]);
      expect(shown, [100]);
      expect(freed, [1]);
    },
  );
}
