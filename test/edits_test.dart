import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:plus2stop/edits.dart';

void main() {
  late Directory temp;
  late EditBook book;
  late String path;
  setUp(() {
    temp = Directory.systemTemp.createTempSync('luma-history');
    path = '${temp.path}/test.db';
    book = EditBook.open(path);
  });
  tearDown(() {
    book.dispose();
    temp.deleteSync(recursive: true);
  });
  test(
    'edits reopen, redo survives, alternate history truncates only that photo',
    () {
      final h = History(book, 1, {});
      expect(h.canUndo, false);
      expect(h.add('Light', {'exposure': 1}), true);
      expect(h.add('Light', {'exposure': 1}), false);
      h.add('Light', {'exposure': 2});
      History(book, 2, {'grain': 10});
      book.dispose();
      book = EditBook.open(path);
      final resumed = History(book, 1, {'exposure': 1});
      expect(resumed.canRedo, true);
      expect(resumed.index, 1);
      resumed.add('Color', {'tint': 4});
      expect(resumed.canRedo, false);
      expect(book.history(1).last.name, 'Color');
      expect(book.history(2).last.recipe['grain'], 10);
    },
  );
  test('failed batch preserves history and redo for every photo', () {
    final h = History(book, 1, {});
    h.add('Prior', {'temperature': 10});
    expect(
      () => book.batch(() {
        History(book, 1, {}).add('Replacement', {'tint': 8});
        History(book, 2, {}).add('New', {'grain': 1});
        throw StateError('interrupted');
      }),
      throwsStateError,
    );
    expect(book.history(2), isEmpty);
    expect(book.history(1).last.name, 'Prior');
    History(book, 2, {});
    expect(book.history(2).length, 1);
  });
  test('styles transfer color only; versions retain masks and framing', () {
    final data = {
      'exposure': 1,
      'turns': 1,
      'masks': [
        {'type': 'linear'},
      ],
    };
    book.save(null, 'New', data);
    book.save(1, 'New', data);
    expect(book.styles.single.recipe, {'exposure': 1});
    expect(book.versions(1).single.recipe, data);
    book.remove(1, 'New');
    expect(book.versions(1), isEmpty);
    expect(book.styles.length, 1);
  });
}
