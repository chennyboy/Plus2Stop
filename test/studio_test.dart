import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plus2stop/chrome.dart';
import 'package:plus2stop/dialogs.dart';
import 'package:plus2stop/library/library.dart';
import 'package:plus2stop/main.dart' show Studio;
import 'package:path/path.dart' as p;

void main() {
  testWidgets(
    'minimum desktop window: edit, compare, rate, export options and return to grid',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync('lf-studio-test-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final db = p.join(dir.path, 'library.sqlite');
      final file = File(p.join(dir.path, 'image.png'))
        ..writeAsBytesSync(
          base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
          ),
        );
      final catalog = Catalog.open(db);
      catalog.add(file.path, file.path, {
        'width': 1,
        'height': 1,
        'sha256': sha256.convert(file.readAsBytesSync()).toString(),
      });
      catalog.dispose();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(940, 630);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        MaterialApp(
          theme: darkTheme(),
          home: Studio(
            root: dir.path,
            engine: p.absolute(
              'engine',
              'target',
              'release',
              'plus2stop_engine.exe',
            ),
          ),
        ),
      );
      await tester.pump();
      Future<void> key(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
      }

      await key(LogicalKeyboardKey.f8);
      expect(find.text('Catalog care'), findsOneWidget);
      expect(find.text('Check files'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await key(LogicalKeyboardKey.keyD);
      await key(LogicalKeyboardKey.keyL);
      expect(find.text('Black & White'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'golden hour');
      await tester.pump();
      expect(find.text('Golden hour'), findsOneWidget);
      await tester.tap(find.text('Golden hour'));
      await tester.pump();
      await key(LogicalKeyboardKey.keyL);
      await key(LogicalKeyboardKey.keyB);
      await key(LogicalKeyboardKey.keyC);
      await key(LogicalKeyboardKey.keyM);
      await key(LogicalKeyboardKey.keyE);
      await key(LogicalKeyboardKey.digit5);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await key(LogicalKeyboardKey.keyC);
      await key(LogicalKeyboardKey.keyV);
      expect(find.text('Paste settings · 1 photo'), findsOneWidget);
      expect(find.widgetWithText(FilterChip, 'Look only'), findsOneWidget);
      await tester.tap(find.text('Apply settings'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      await key(LogicalKeyboardKey.keyE);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      expect(find.byType(ExportDialog), findsOneWidget);
      await tester.tap(find.text('Display P3'));
      await tester.pump();
      expect(find.textContaining('Preview stays sRGB'), findsOneWidget);
      await tester.tap(find.text('16-bit TIFF'));
      await tester.pump();
      expect(find.text('image-developed.tif'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final drag = await tester.startGesture(
        tester.getCenter(find.text('Exposure')) + const Offset(96, 0),
      );
      await drag.moveBy(const Offset(38, 0));
      await tester.pump();
      await key(LogicalKeyboardKey.keyG);
      await drag.up();
      expect(find.byType(LibraryView), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      final restored = Catalog.open(db);
      expect(restored.current!.rating, 5);
      expect(restored.current!.recipe['exposure'], greaterThan(0));
      expect(restored.current!.recipe['look']['settings']['temperature'], 22);
      expect(restored.current!.recipe.containsKey('temperature'), false);
      restored.dispose();
    },
  );
}
