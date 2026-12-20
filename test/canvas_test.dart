import 'dart:ui' as ui;
import 'package:flutter/material.dart' hide Viewport;
import 'package:flutter_test/flutter_test.dart';
import 'package:plus2stop/canvas.dart';
import 'package:plus2stop/edits.dart';

void main() {
  test(
    'one native pixel stays one physical pixel on resize and DPI change',
    () {
      final view = Viewport();
      const size = Size(975, 648), native = Size(8101, 6000);
      view.layout(size, native, 1.5);
      view.toggleActual();
      final frame = view.layout(size, native, 1.5);
      expect(frame.width * 1.5, closeTo(8101, .0001));
      expect(frame.left * 1.5, closeTo((frame.left * 1.5).round(), .0001));
      final resized = view.layout(const Size(1220, 820), native, 2);
      expect(resized.width * 2, closeTo(8101, .0001));
      view.move(
        const Offset(100000, -200000),
        resized.size,
        const Size(1220, 820),
      );
      final moved = view.layout(const Size(1220, 820), native, 2);
      final roi = view.visible(const Size(1220, 820), native, moved);
      expect(roi.left, 0);
      expect(roi.bottom, 6000);
      expect(view.percent, closeTo(100, .0001));
      view.fit();
      expect(view.pan, Offset.zero);
      view.dispose();
    },
  );
  testWidgets(
    'canvas commits a single bounded crop and dragging compare leaves edits alone',
    (tester) async {
      final view = Viewport();
      addTearDown(view.dispose);
      final picture = ui.PictureRecorder();
      ui.Canvas(picture).drawColor(Colors.grey, BlendMode.src);
      final src = picture.endRecording();
      final image = src.toImageSync(640, 480);
      src.dispose();
      addTearDown(image.dispose);
      Recipe data = {};
      int saved = 0;
      Widget frame(String tool) => MaterialApp(
        home: StatefulBuilder(
          builder: (context, set) => ListenableBuilder(
            listenable: view,
            builder: (context, _) => PhotoCanvas(
              image: image,
              before: tool == 'compare' ? image : null,
              viewport: view,
              recipe: data,
              tool: tool,
              mask: 0,
              actualZoom: 2,
              change: (r, done) {
                set(() => data = r);
                if (done) saved++;
              },
            ),
          ),
        ),
      );
      await tester.pumpWidget(frame('crop'));
      await tester.dragFrom(const Offset(26, 20), const Offset(108, 78));
      await tester.pump();
      expect(saved, 1);
      expect(cropOf(data).left, closeTo(.14, .02));
      expect(cropOf(data).top, closeTo(.14, .02));
      await tester.pumpWidget(frame('compare'));
      await tester.dragFrom(const Offset(400, 300), const Offset(172, 0));
      await tester.pump();
      expect(view.split, closeTo(.715, .01));
      expect(saved, 1);
      await tester.pumpWidget(frame('edit'));
      await tester.tapAt(const Offset(400, 300));
      await tester.pump(const Duration(milliseconds: 90));
      await tester.tapAt(const Offset(400, 300));
      await tester.pump();
      expect(view.zoom, 2);
      await tester.dragFrom(const Offset(400, 300), const Offset(100, 50));
      expect(view.pan.dx, greaterThan(0));
      view.fit();
      await tester.pump();
      expect(view.pan, Offset.zero);
      final pad = await tester.createGesture(
        kind: ui.PointerDeviceKind.trackpad,
      );
      const center = Offset(400, 300);
      await pad.panZoomStart(center);
      await pad.panZoomUpdate(center, scale: 1.5);
      await tester.pump();
      await pad.panZoomUpdate(center, scale: 2, pan: const Offset(12, 8));
      await tester.pump();
      await pad.panZoomEnd();
      expect(view.zoom, 2);
      expect(view.pan, const Offset(12, 8));
      expect(saved, 1);
      view.fit();
      await tester.pump();
      data = {
        'masks': [
          {'type': 'brush', 'radius': .1, 'points': []},
        ],
      };
      await tester.pumpWidget(frame('mask'));
      final stroke = await tester.startGesture(const Offset(200, 180));
      await tester.pump();
      await stroke.moveTo(const Offset(250, 220));
      await tester.pump();
      await stroke.moveTo(const Offset(380, 310));
      await tester.pump();
      await stroke.up();
      await tester.pump();
      expect(saved, 2);
      expect(data['masks'][0]['points'], hasLength(3));
      await tester.tapAt(const Offset(650, 200));
      await tester.pump();
      expect(data['masks'][0]['breaks'], [3]);
      expect(data['masks'][0]['points'], hasLength(4));
      await tester.pump(const Duration(milliseconds: 450));
      expect(tester.takeException(), isNull);
    },
  );
}
