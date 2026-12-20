import 'dart:io';
import 'package:flutter/material.dart' hide Viewport;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plus2stop/chrome.dart';
import 'package:plus2stop/canvas.dart';
import 'package:plus2stop/sync.dart';
import 'package:plus2stop/survey.dart';
import 'package:plus2stop/library/catalog.dart';

void main() {
  test('linked pan preserves relative scene center at 1:1 across sensors', () {
    final v = Viewport()
      ..actual = 4
      ..zoom = 4
      ..pan = const Offset(200, -300);
    final b = Viewport()..actual = 8;
    AlignmentPoint(
      v,
      const Size(3000, 2000),
      2,
    ).apply(b, const Size(6000, 4000), 2);
    expect(b.percent, 100);
    expect(b.pan, const Offset(400, -600));
    AlignmentPoint(
      v..fit(),
      const Size(3000, 2000),
      2,
    ).apply(b, const Size(6000, 4000), 2);
    expect(b.zoom, 1);
    expect(b.pan, Offset.zero);
  });
  test('selective transfer never changes other groups, crop or masks', () {
    final source = {'temperature': 8, 'denoise': 30, 'turns': 1};
    final target = {
      'exposure': 1,
      'temperature': -8,
      'tint': 10,
      'angle': 3,
      'crop': [.1, .2, .9, .8],
      'masks': [
        {'type': 'brush'},
      ],
    };
    final merge = Transfer(groups['White balance']!).apply(source, target);
    expect(merge, {...target, 'temperature': 8});
    expect(
      Transfer(groups['White balance']!, replace: true).apply(source, target),
      Map.of(merge)..remove('tint'),
    );
    expect(target['tint'], 10);
  });
  testWidgets(
    'pair culling is independent of filter reconciliation and selection',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync('lf-survey-');
      final c = Catalog.open('${dir.path}/db');
      addTearDown(() {
        c.dispose();
        dir.deleteSync(recursive: true);
      });
      for (final id in ['one', 'two', 'three']) {
        c.add('${dir.path}/$id.jpg', '', {});
      }
      c.browse(section: LibrarySection.unrated);
      final ids = c.visible.map((p) => p.id).toList();
      await tester.pumpWidget(
        MaterialApp(
          theme: darkTheme(),
          home: Survey(catalog: c, ids: ids, worker: 'missing.exe'),
        ),
      );
      await tester.pump();
      Future<void> key(LogicalKeyboardKey k) async {
        await tester.sendKeyEvent(k);
        await tester.pump();
      }

      await key(LogicalKeyboardKey.digit4);
      expect(c.byId(ids[1])!.rating, 4);
      expect(c.visible.length, 2);
      await key(LogicalKeyboardKey.keyS);
      await key(LogicalKeyboardKey.arrowRight);
      await key(LogicalKeyboardKey.keyP);
      expect(c.byId(ids[2])!.flag, 1);
      expect(find.text('two.jpg'), findsOneWidget);
      expect(c.undoCull(), isTrue);
      expect(c.byId(ids[2])!.flag, 0);
      expect(c.undoCull(), isTrue);
      expect(c.byId(ids[1])!.rating, 0);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 100));
    },
  );
}
