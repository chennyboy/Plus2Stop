import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plus2stop/library/library.dart';

void main() {
  late Catalog c;
  late List<String> calls;
  setUp(() {
    c = Catalog.open(':memory:');
    calls = [];
  });
  tearDown(() => c.dispose());

  Future<void> mount(
    WidgetTester t, {
    int count = 8,
    double width = 1000,
    bool canPaste = true,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = Size(width, 500);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    for (int i = 1; i <= count; i++) {
      c.add('IMG_$i.jpg', 'missing_$i.jpg', {
        'width': 100,
        'height': 200,
        'lens': '50 mm',
        'camera': 'Camera $i',
      });
    }
    if (count > 0) c.select(count);
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: LibraryView(
            catalog: c,
            canPaste: canPaste,
            onImport: () => calls.add('import'),
            onOpen: () => calls.add('open'),
            onCopy: () => calls.add('copy'),
            onPaste: () => calls.add('paste'),
            onExport: () => calls.add('export'),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder target) async {
    await t.tap(target);
    await t.pumpAndSettle();
  }

  Future<void> key(
    WidgetTester t,
    LogicalKeyboardKey key, {
    LogicalKeyboardKey? modifier,
  }) async {
    if (modifier != null) await t.sendKeyDownEvent(modifier);
    await t.sendKeyEvent(key);
    if (modifier != null) await t.sendKeyUpEvent(modifier);
    await t.pumpAndSettle();
  }

  testWidgets('empty states distinguish import and no matches', (t) async {
    await mount(t, count: 0);
    await tap(t, find.text('Import photos'));
    expect(calls, ['import']);
    c.add('rose.jpg', 'missing.jpg', {});
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'tree');
    await t.pumpAndSettle();
    expect(find.text('No matching photos'), findsOneWidget);
    await tap(t, find.text('Clear filters'));
    expect(c.current!.name, 'rose.jpg');
    expect(
      t.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
  });

  testWidgets(
    'single click is immediate, double click opens and range honors modifiers',
    (t) async {
      await mount(t);
      final item = find.byKey(const ValueKey(7));
      await t.tap(item);
      await t.pump(const Duration(milliseconds: 70));
      expect(c.current!.id, 7);
      await t.tap(item);
      await t.pumpAndSettle();
      expect(calls, ['open']);
      await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tap(t, find.byKey(const ValueKey(5)));
      await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(c.selectionCount, 3);
      await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tap(t, find.byKey(const ValueKey(6)));
      await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      expect(c.selectionCount, 2);
      await key(t, LogicalKeyboardKey.digit4);
      await key(t, LogicalKeyboardKey.keyP);
      expect(c.selected.every((p) => p.rating == 4 && p.flag == 1), isTrue);
      expect(c.photos[5].flag, 0);
      await tap(t, find.text('Picks'));
      expect(c.visible.length, 2);
      await key(
        t,
        LogicalKeyboardKey.keyA,
        modifier: LogicalKeyboardKey.controlLeft,
      );
      expect(c.selectionCount, 2);
      await key(t, LogicalKeyboardKey.keyU);
      expect(c.visible, isEmpty);
    },
  );

  testWidgets(
    'rating and sort menus, search, keyboard focus, info and callbacks',
    (t) async {
      await mount(t);
      c.rate(7, 5);
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('Filter by rating'));
      await tap(t, find.text('5 stars'));
      expect(c.visible.single.id, 7);
      await tap(t, find.byTooltip('Sort photos'));
      await tap(t, find.text('File name'));
      expect(c.sort, PhotoSort.name);
      await tap(t, find.byTooltip('Filter by rating'));
      await tap(t, find.text('Any rating'));
      await key(
        t,
        LogicalKeyboardKey.keyF,
        modifier: LogicalKeyboardKey.controlLeft,
      );
      expect(
        t.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
        isTrue,
      );
      await t.enterText(find.byType(TextField), 'IMG_3');
      await key(t, LogicalKeyboardKey.keyP);
      expect(c.current!.id, 3);
      expect(c.current!.flag, 0);
      await key(t, LogicalKeyboardKey.escape);
      expect(c.query, isEmpty);
      await key(t, LogicalKeyboardKey.arrowRight);
      expect(c.current!.id, 4);
      await key(t, LogicalKeyboardKey.enter);
      await tap(t, find.byTooltip('Copy edits from active photo'));
      await tap(t, find.byTooltip('Paste edits to selection'));
      await tap(t, find.byTooltip('Export selection'));
      await tap(t, find.byTooltip('Show photo info'));
      expect(find.text('Camera 4'), findsOneWidget);
      await tap(t, find.text('Open in Develop'));
      expect(calls, ['open', 'copy', 'paste', 'export', 'open']);
      await tap(t, find.byTooltip('Close photo info'));
      expect(find.text('Camera 4'), findsNothing);
    },
  );

  testWidgets(
    'create album from selection, tag and remove from album, never from disk',
    (t) async {
      await mount(t, width: 1440);
      c.toggle(7);
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('Add to album'));
      await tap(t, find.text('New album…'));
      await t.enterText(find.byType(TextFormField), 'Trip');
      await t.pump();
      await tap(t, find.text('Create'));
      expect(c.albumSize(c.albums.keys.single), 2);
      await tap(t, find.byTooltip('Add tag'));
      await t.enterText(find.byType(TextFormField), 'Alps');
      await t.pump();
      await tap(t, find.text('Add tag'));
      expect(c.tagCounts, {'alps': 2});
      await tap(t, find.text('Trip'));
      expect(c.visible.length, 2);
      await tap(t, find.byTooltip('Add to album'));
      await tap(t, find.text('Remove from album'));
      expect(c.visible.length, 1);
      await tap(t, find.byTooltip('Manage Trip'));
      await tap(t, find.text('Delete album…'));
      await tap(t, find.text('Delete'));
      expect(c.albums, isEmpty);
      expect(c.photos.length, 8);
      await tap(t, find.byTooltip('Selection actions'));
      await tap(t, find.text('Remove from library…'));
      await tap(t, find.text('Cancel'));
      expect(c.photos.length, 8);
    },
  );

  testWidgets(
    'virtual grid follows keyboard across 1000 items and resizes safely',
    (t) async {
      await mount(t, count: 1000, width: 1680, canPaste: false);
      expect(find.byType(Image).evaluate().length, lessThan(100));
      expect(find.byKey(const ValueKey(1)), findsNothing);
      await key(t, LogicalKeyboardKey.end);
      expect(c.current!.id, 1);
      expect(find.byKey(const ValueKey(1)), findsOneWidget);
      await tap(t, find.byTooltip('Paste edits to selection'));
      expect(calls, isEmpty);
      for (final w in [1000.0, 1200.0, 1440.0, 1900.0]) {
        t.view.physicalSize = Size(w, 500);
        c.setLayout(showInfo: true, tileWidth: 140);
        await t.pumpAndSettle();
        expect(find.byKey(const ValueKey(1)), findsOneWidget);
        expect(t.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'rail requests reveal the right group and Edit differs from Open',
    (t) async {
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      for (var i = 1; i <= 9; i++) {
        c.add('image$i.jpg', 'missing.jpg', {});
      }
      for (var i = 0; i < 36; i++) {
        c.createAlbum('Album $i');
      }
      c.select(8);
      c.tagMany([8], 'coast');
      Future<void> show(
        LibraryPanel panel,
        int request, {
        double width = 880,
        double scale = 1,
      }) async {
        t.view.physicalSize = Size(width, 542);
        await t.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData.fromView(
                t.view,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: LibraryView(
                  catalog: c,
                  panel: panel,
                  panelRequest: request,
                  onOpen: () => calls.add('open'),
                  onEdit: () => calls.add('edit'),
                  onCompare: () => calls.add('compare'),
                  onImport: () {},
                  onExport: () {},
                  onCopy: () {},
                  onPaste: () {},
                  canPaste: false,
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }

      await show(LibraryPanel.photos, 0, width: 1380);
      expect(
        t.getTopLeft(find.byKey(const ValueKey(9))).dy,
        t.getCenter(find.text('All photos').first).dy - 22,
      );
      await key(t, LogicalKeyboardKey.enter);
      await tap(t, find.text('Edit'));
      expect(calls, ['open', 'edit']);
      await show(LibraryPanel.albums, 1);
      expect(find.text('Album 0').hitTestable(), findsOneWidget);
      await tap(t, find.byTooltip('Hide collections'));
      expect(find.text('Albums'), findsNothing);
      await show(LibraryPanel.albums, 2);
      expect(find.text('Album 0').hitTestable(), findsOneWidget);
      await show(LibraryPanel.tags, 3, scale: 1.25);
      expect(find.text('coast').hitTestable(), findsOneWidget);
      await tap(t, find.byTooltip('Show photo info'));
      expect(find.text('Photo info'), findsOneWidget);
      await show(LibraryPanel.tags, 4, scale: 2);
      expect(find.text('coast').hitTestable(), findsOneWidget);
      await tap(t, find.text('coast'));
      expect(c.visible.single.id, 8);
      await show(LibraryPanel.photos, 5, scale: 2);
      await tap(t, find.text('All photos').first);
      expect(c.visible.length, 9);
    },
  );
}
