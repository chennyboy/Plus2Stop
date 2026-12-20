import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:plus2stop/home.dart';
import 'package:plus2stop/jobs.dart';
import 'package:plus2stop/library/catalog.dart';
import 'package:plus2stop/theme.dart';

void main() {
  late Catalog catalog;
  late PhotoJobs jobs;
  late Directory root;
  late List<String> actions;

  setUp(() {
    root = Directory.systemTemp.createTempSync('plus2stop-home-');
    catalog = Catalog.open(':memory:');
    jobs = PhotoJobs(catalog, root, engine: 'unused');
    actions = [];
  });

  tearDown(() {
    jobs.dispose();
    catalog.dispose();
    root.deleteSync(recursive: true);
  });

  Future<void> showHome(
    WidgetTester tester, {
    Size size = const Size(1380, 812),
    double scale = 1,
    String? name,
    List<Photo> edited = const [],
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        theme: darkTheme(),
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(scale),
          ),
          child: HomeView(
            catalog: catalog,
            jobs: jobs,
            recentImports: catalog.photos,
            recentEdits: edited,
            firstName: name,
            addPhotos: () => actions.add('add'),
            choosePhotos: () => actions.add('choose'),
            importFolder: () => actions.add('folder'),
            viewLibrary: () => actions.add('library'),
            openPhoto: (photo) => actions.add('open ${photo.id}'),
            continueEditing: (photo) => actions.add('edit ${photo.id}'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Photo add(String name) =>
      catalog.add(p.join(root.path, name), 'missing.jpg', {});

  testWidgets('First launch offers photos and folders, without empty recents', (
    tester,
  ) async {
    await showHome(tester, size: const Size(880, 542));
    expect(find.text('Welcome to Plus2Stop'), findsOneWidget);
    expect(find.text('Recent'), findsNothing);
    expect(find.text('Continue editing'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.tap(find.text('Import a folder'));
    expect(actions, ['choose', 'folder']);
    jobs.progress.start('Importing');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose photos'));
    expect(actions, ['choose', 'folder']);
    jobs.progress.end();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose photos'));
    expect(actions.last, 'choose');
  });

  testWidgets(
    'Home resumes the newest edit and opens the chosen recent photo',
    (tester) async {
      add('one.dng');
      final last = add('two.dng');
      await showHome(tester, name: 'Taylor', edited: [last]);
      expect(find.text('Welcome back, Taylor'), findsOneWidget);
      await tester.tap(find.text('Continue editing'));
      await tester.tap(find.text('Add photos'));
      await tester.tap(find.text('View library'));
      await tester.tap(
        find.byTooltip('Open one.dng, 1 of 2, unflagged, 0 of 5 stars'),
      );
      expect(actions, ['edit 2', 'add', 'library', 'open 1']);
      await tester.tap(find.text('Edits'));
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(2));
      await tester.tap(find.text('Hide'));
      await tester.pumpAndSettle();
      expect(find.text('Continue editing'), findsNothing);
      expect(find.byType(Image), findsOneWidget);
      await tester.tap(find.byType(Image));
      expect(actions.last, 'open 2');
      await tester.tap(find.text('Show'));
      await tester.pumpAndSettle();
      expect(find.text('Continue editing'), findsOneWidget);
    },
  );

  testWidgets('No edit to resume and no local name are valid states', (
    tester,
  ) async {
    add('a.dng');
    await showHome(tester, size: const Size(880, 542));
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Continue editing'), findsNothing);
    await tester.tap(find.text('Edits'));
    await tester.pumpAndSettle();
    expect(find.text('Photos you edit will appear here.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Recent photos are aligned and operable by keyboard', (
    tester,
  ) async {
    for (var i = 1; i <= 9; i++) {
      add('frame-$i.dng');
    }
    await showHome(tester);
    final photos = find.byType(Image);
    expect(
      tester.getTopRight(photos.at(4)).dx,
      closeTo(tester.getTopRight(photos.last).dx, .01),
    );
    Focus.of(tester.element(photos.first)).requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(actions, ['open 2']);
  });

  testWidgets(
    'Large text at the minimum Mac window size keeps both sections reachable',
    (tester) async {
      const small = Size(880, 542);
      await showHome(tester, size: small, scale: 2);
      await tester.ensureVisible(find.text('Import a folder'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Import a folder'));
      final last = add('an unusually long filename with many spaces.dng');
      await showHome(
        tester,
        size: small,
        scale: 2,
        name: 'A very long name',
        edited: [last],
      );
      await tester.ensureVisible(find.text('Continue editing'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue editing'));
      await tester.ensureVisible(find.text('View library'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('View library'));
      expect(actions, ['folder', 'edit 1', 'library']);
      expect(tester.takeException(), isNull);
    },
  );
}
