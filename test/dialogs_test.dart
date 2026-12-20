import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:plus2stop/backup.dart';
import 'package:plus2stop/care.dart';
import 'package:plus2stop/library/catalog.dart';
import 'package:plus2stop/theme.dart';
import 'package:plus2stop/delivery.dart';
import 'package:plus2stop/delivery_panel.dart';
import 'package:plus2stop/dialogs.dart';
import 'package:plus2stop/edits.dart';
import 'package:plus2stop/sync.dart';

Future<BuildContext> _workspace(
  WidgetTester tester, {
  double scale = 1,
  TextDirection direction = TextDirection.ltr,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(940, 630);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    MaterialApp(
      theme: darkTheme(),
      home: const Scaffold(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: Directionality(textDirection: direction, child: child!),
      ),
    ),
  );
  return tester.element(find.byType(Scaffold));
}

void main() {
  testWidgets('import offers separate choices for photos and folders', (
    tester,
  ) async {
    final context = await _workspace(tester);
    for (final directory in [false, true]) {
      final result = pickImport(context);
      await tester.pumpAndSettle();
      await tester.tap(
        find.text(directory ? 'Import a folder' : 'Choose photos'),
      );
      await tester.pumpAndSettle();
      expect(await result, directory);
    }
  });

  testWidgets('export keeps preview and validation visible at minimum size', (
    tester,
  ) async {
    final context = await _workspace(tester);
    final result = showDialog<ExportSpec>(
      context: context,
      builder: (_) => ExportDialog(source: p.absolute('image.ARW'), count: 2),
    );
    await tester.pumpAndSettle();
    expect(find.text('image-developed.jpg'), findsOneWidget);
    await tester.tap(find.text('sRGB'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Display P3'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('JPEG'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('16-bit TIFF'));
    await tester.pumpAndSettle();
    expect(find.text('Quality'), findsNothing);
    expect(find.textContaining('Preview stays sRGB'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '66000');
    await tester.pump();
    expect(find.textContaining('65,535'), findsOneWidget);
    final submit = find.widgetWithText(FilledButton, 'Export 2 photos');
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    await tester.enterText(find.byType(TextField).first, '2400');
    await tester.enterText(find.byType(TextField).last, '-proof');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Number files'));
    await tester.tap(find.text('Number files'));
    await tester.pumpAndSettle();
    expect(find.text('001-image-proof.tif'), findsOneWidget);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    final spec = (await result)!;
    expect(spec.profile, 'p3');
    expect(spec.extension, 'tif');
    expect(spec.size, 2400);
    expect(spec.number, isTrue);
    expect(spec.suffix, '-proof');
  });

  testWidgets('selective paste can reset missing groups only when requested', (
    tester,
  ) async {
    final context = await _workspace(tester);
    final result = syncDialog(context, {'exposure': 1}, 2);
    await tester.pumpAndSettle();
    final light = find.widgetWithText(FilterChip, 'Light');
    expect(tester.widget<FilterChip>(light).onSelected, isNull);
    await tester.tap(find.text('Reset missing values'));
    await tester.pumpAndSettle();
    await tester.tap(light);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply settings'));
    await tester.pumpAndSettle();
    final transfer = (await result)!;
    expect(transfer.replace, isTrue);
    expect(transfer.apply({'exposure': 1}, {'contrast': 20, 'angle': 5}), {
      'exposure': 1,
      'angle': 5,
    });
  });

  testWidgets('help and empty queue show the platform export shortcut', (
    tester,
  ) async {
    final context = await _workspace(tester);
    final book = EditBook.open(':memory:');
    final queue = ExportQueue(book.db);
    addTearDown(() {
      queue.dispose();
      book.dispose();
    });
    final keys = Platform.isMacOS ? '⇧⌘E' : 'Ctrl+Shift+E';
    final help = shortcuts(context);
    await tester.pumpAndSettle();
    expect(find.text(keys), findsOneWidget);
    expect(find.text('F6'), findsOneWidget);
    expect(find.text('Tab / Shift+Tab'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await help;
    if (!context.mounted) fail('Workspace closed with the dialog');
    final jobs = deliveries(context, queue);
    await tester.pumpAndSettle();
    expect(find.textContaining(keys), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await jobs;
  });
  testWidgets('export dimensions account for rotation, crop and no upscaling', (
    tester,
  ) async {
    final context = await _workspace(tester);
    final catalog = Catalog.open(':memory:');
    addTearDown(catalog.dispose);
    final path = p.absolute('image.dng');
    final item = catalog.add(path, '', {'width': 6000, 'height': 4000});
    catalog.saveRecipe(item.id, {
      'turns': 1,
      'crop': [0.25, 0, 0.75, 1],
    });
    final result = showDialog<ExportSpec>(
      context: context,
      builder: (_) =>
          ExportDialog(source: path, photo: catalog.byId(item.id), count: 1),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('2000 × 6000 px'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '3000');
    await tester.pumpAndSettle();
    expect(find.textContaining('1000 × 3000 px'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '9000');
    await tester.pumpAndSettle();
    expect(find.textContaining('2000 × 6000 px'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await result, isNull);
  });

  testWidgets(
    'queue retains paused jobs and can cancel or retry with large text',
    (tester) async {
      final context = await _workspace(tester, scale: 2);
      final catalog = Catalog.open(':memory:');
      final book = EditBook.open(':memory:');
      final queue = ExportQueue(book.db)..pause(true);
      addTearDown(() {
        queue.dispose();
        book.dispose();
        catalog.dispose();
      });
      final item = catalog.add(p.absolute('coast.dng'), '', {
        'sha256': 'a' * 64,
      });
      queue.add([item], ExportSpec(p.absolute('out')));
      final result = deliveries(context, queue, catalog: catalog);
      await tester.pumpAndSettle();
      expect(find.text('coast-developed.jpg'), findsOneWidget);
      expect(find.text('Waiting'), findsOneWidget);
      await tester.ensureVisible(find.text('Cancel export'));
      await tester.tap(find.text('Cancel export'));
      await tester.pumpAndSettle();
      expect(find.text('Cancelled'), findsOneWidget);
      await tester.ensureVisible(find.text('Retry export'));
      await tester.tap(find.text('Retry export'));
      await tester.pumpAndSettle();
      expect(queue.pending, 1);
      expect(queue.paused, isTrue);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await result;
    },
  );

  testWidgets('dialog controls remain reachable at 200% and right to left', (
    tester,
  ) async {
    final context = await _workspace(
      tester,
      scale: 2,
      direction: TextDirection.rtl,
    );
    final dir = Directory.systemTemp.createTempSync('plus2stop-dialog-');
    final catalog = Catalog.open(':memory:');
    addTearDown(() {
      catalog.dispose();
      dir.deleteSync(recursive: true);
    });
    Future<void> dismiss() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    }

    final picker = pickImport(context);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Import a folder'));
    await tester.tap(find.text('Import a folder'));
    await tester.pumpAndSettle();
    expect(await picker, isTrue);
    if (!context.mounted) fail('Workspace disposed');
    final result = showDialog<ExportSpec>(
      context: context,
      builder: (_) => ExportDialog(source: p.absolute('image.dng'), count: 1),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('sRGB'));
    await tester.tap(find.text('sRGB'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Display P3'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export 1 photo'));
    await tester.pumpAndSettle();
    expect((await result)!.profile, 'p3');
    if (!context.mounted) fail('Workspace disposed');
    final sync = syncDialog(context, {'exposure': 1}, 1);
    await tester.pumpAndSettle();
    await dismiss();
    expect(await sync, isNull);
    if (!context.mounted) fail('Workspace disposed');
    final help = shortcuts(context);
    await tester.pumpAndSettle();
    await dismiss();
    await help;
    if (!context.mounted) fail('Workspace disposed');
    final care = showDialog<void>(
      context: context,
      builder: (ctx) => CatalogCare(
        vault: Vault(dir.path),
        catalog: catalog,
        switched: () {},
        close: () => Navigator.pop(ctx),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Check files'), findsOneWidget);
    await tester.tap(find.text('Backup'));
    await tester.pumpAndSettle();
    expect(find.text('Back up now'), findsOneWidget);
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();
    expect(find.text('Choose folder…'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await care;
  });
}
