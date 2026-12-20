// Optional desktop visual QA: pass --dart-define=LIBRARY_QA=<temp directory>
// containing photos.json: [{path,thumbnail,width,height}, ...] (15+ samples).
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plus2stop/library/library.dart';
import 'package:plus2stop/theme.dart';
import 'package:path/path.dart' as p;

void main() {
  const qa = String.fromEnvironment('LIBRARY_QA');
  if (qa.isEmpty) return; // No sample files required for the test suite.
  testWidgets('capture real-photo workstation previews', (tester) async {
    final content =
        jsonDecode(File(p.join(qa, 'photos.json')).readAsStringSync()) as List;
    final catalog = Catalog.open(':memory:');
    addTearDown(catalog.dispose);
    final key = GlobalKey();
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.runAsync(() async {
      if (Platform.isWindows) {
        final segoe = FontLoader('Segoe UI');
        for (final file in ['segoeui', 'seguisb', 'segoeuib']) {
          segoe.addFont(
            File(
              'C:/Windows/Fonts/$file.ttf',
            ).readAsBytes().then(ByteData.sublistView),
          );
        }
        await segoe.load();
      } else if (Platform.isMacOS) {
        final system = FontLoader('System');
        system.addFont(
          File(
            '/System/Library/Fonts/SFNS.ttf',
          ).readAsBytes().then(ByteData.sublistView),
        );
        await system.load();
      }
      await (FontLoader('packages/lucide_icons_flutter/Lucide')..addFont(
            rootBundle.load('packages/lucide_icons_flutter/assets/lucide.ttf'),
          ))
          .load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    });
    final theme = darkTheme();
    final app = MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: Platform.isMacOS
          ? theme.copyWith(
              textTheme: theme.textTheme.apply(fontFamily: 'System'),
            )
          : theme,
      home: RepaintBoundary(
        key: key,
        child: LibraryView(
          catalog: catalog,
          onOpen: () {},
          onImport: () {},
          onCopy: () {},
          onPaste: () {},
          onExport: () {},
          canPaste: true,
        ),
      ),
    );
    Future<void> shot(String name, Size size) async {
      tester.view.physicalSize = size;
      await tester.pumpWidget(app);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final image =
            await (key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(
          p.join(qa, '$name.png'),
        ).writeAsBytes(data!.buffer.asUint8List());
        image.dispose();
      });
      expect(tester.takeException(), isNull);
    }

    await shot('empty', const Size(1000, 500));
    for (final row in content) {
      catalog.add(row['path'], row['thumbnail'], {
        'width': row['width'],
        'height': row['height'],
      });
    }
    await tester.runAsync(() async {
      final context = key.currentContext!;
      await Future.wait(
        catalog.photos.map(
          (photo) => precacheImage(FileImage(File(photo.thumbnail)), context),
        ),
      );
    });
    final album = catalog.createAlbum('Landscapes');
    catalog.setMembership(album, [15, 14, 13, 12, 11, 10]);
    catalog.flagMany([14, 10, 8], 1);
    catalog.rateMany([14, 8], 5);
    catalog.rateMany([15, 11, 4], 4);
    catalog.tagMany([14, 13, 8], 'landscape');
    catalog.select(14);
    await shot('desktop', const Size(1440, 810));
    catalog.toggle(13);
    catalog.toggle(11);
    await shot('compact', const Size(1000, 500));
    catalog.setLayout(showInfo: true);
    await shot('compact-info', const Size(1000, 500));
  });
}
