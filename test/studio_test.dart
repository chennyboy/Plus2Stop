import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plus2stop/chrome.dart';
import 'package:plus2stop/dialogs.dart';
import 'package:plus2stop/engine.dart';
import 'package:plus2stop/library/library.dart';
import 'package:plus2stop/main.dart' show Studio;
import 'package:path/path.dart' as p;

void main() {
  testWidgets('empty library opens import from the platform shortcut', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('plus2stop-empty-');
    addTearDown(() => dir.deleteSync(recursive: true));
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(940, 630);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        theme: darkTheme(),
        home: Studio(root: dir.path, engine: 'unused'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Welcome to Plus2Stop'), findsOneWidget);
    if (Platform.isMacOS) {
      expect(find.byType(WindowStrip), findsNothing);
      expect(find.text('Home'), findsNothing);
    }
    expect(find.bySemanticsLabel('Plus2Stop Home'), findsOneWidget);
    final modifier = Platform.isMacOS
        ? LogicalKeyboardKey.metaLeft
        : LogicalKeyboardKey.controlLeft;
    await tester.sendKeyDownEvent(modifier);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.sendKeyUpEvent(modifier);
    await tester.pumpAndSettle();
    expect(find.text('Add to library'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Add to library'), findsNothing);
    expect(find.text('Choose photos'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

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
              ImageWorker.binaryName,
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
      if (Platform.isMacOS) expect(find.byType(WindowStrip), findsNothing);
      await key(LogicalKeyboardKey.tab);
      expect(find.text('Exposure'), findsOneWidget);
      await key(LogicalKeyboardKey.f6);
      expect(find.byType(TopBar), findsNothing);
      await key(LogicalKeyboardKey.escape);
      expect(find.byType(TopBar), findsOneWidget);
      await tester.tap(find.byTooltip('Hide inspector'));
      await tester.pump();
      expect(find.text('Exposure'), findsNothing);
      await tester.tap(find.byTooltip('Show inspector'));
      await tester.pump();
      expect(find.text('Exposure'), findsOneWidget);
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
      await tester.tap(find.byTooltip('Apply crop'));
      await tester.pump();
      expect(find.text('Exposure'), findsOneWidget);
      await key(LogicalKeyboardKey.keyM);
      await key(LogicalKeyboardKey.keyE);
      await key(LogicalKeyboardKey.digit5);
      final modifier = Platform.isMacOS
          ? LogicalKeyboardKey.metaLeft
          : LogicalKeyboardKey.controlLeft;
      await tester.sendKeyDownEvent(modifier);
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
      await tester.sendKeyUpEvent(modifier);
      expect(find.byType(ExportDialog), findsOneWidget);
      // Let each menu animate without advancing the native preview's timeout
      // by minutes of simulated time while its worker is pending.
      await tester.tap(find.text('sRGB'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Display P3').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('Preview stays sRGB'), findsOneWidget);
      await tester.tap(find.text('JPEG'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('16-bit TIFF').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('image-developed.tif'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final drag = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('Exposure slider'))),
      );
      await drag.moveBy(const Offset(38, 0));
      await tester.pump();
      await key(LogicalKeyboardKey.keyG);
      await drag.up();
      expect(find.byType(LibraryView), findsOneWidget);
      await tester.tap(find.byTooltip('Home'));
      await tester.pump();
      expect(find.text('Continue editing'), findsOneWidget);
      await tester.tap(find.text('Continue editing'));
      await tester.pump();
      expect(find.text('Exposure'), findsOneWidget);
      await key(LogicalKeyboardKey.keyG);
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
