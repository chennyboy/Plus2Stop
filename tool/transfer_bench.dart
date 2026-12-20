import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:plus2stop/edits.dart';
import 'package:plus2stop/sync.dart';

void main() {
  test('500-image history transfer: individual versus one transaction', () {
    final dir = Directory.systemTemp.createTempSync('lf-transfer-bench-');
    addTearDown(() => dir.deleteSync(recursive: true));
    for (final batch in [false, true]) {
      final book = EditBook.open('${dir.path}/history-$batch.db');
      const source = {'temperature': 12, 'exposure': 0.25, 'contrast': 10};
      final selected = Transfer({
        ...groups['White balance']!,
        ...groups['Light']!,
      });
      final watch = Stopwatch()..start();
      void paste() {
        for (int i = 1; i <= 500; i++) {
          final h = History(book, i, {});
          h.add('Paste look', selected.apply(source, h.value));
        }
      }

      if (batch) {
        book.batch(paste);
      } else {
        paste();
      }
      watch.stop();
      for (int i = 1; i <= 500; i++) {
        final entries = book.history(i);
        expect(entries.length, 2);
        expect(entries.last.recipe, {'temperature': 12, 'contrast': 10});
      }
      book.dispose();
      stdout.writeln('batch=$batch: ${watch.elapsedMilliseconds} ms');
    }
  });
}
