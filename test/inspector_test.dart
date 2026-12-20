import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plus2stop/inspector/inspector.dart';

class _Host {
  _Host(this.tool, {this.recipe = const {}, this.selected = -1});
  String tool;
  Map<String, dynamic> recipe;
  int selected;
  final changes = <bool>[];
  bool reset = false;

  Future<void> mount(
    WidgetTester tester, {
    Size viewport = const Size(280, 1100),
    double textScale = 1,
    VoidCallback? onDone,
    VoidCallback? onCancelCrop,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = viewport;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: StatefulBuilder(
          builder: (context, setState) => Inspector(
            recipe: recipe,
            tool: tool,
            histogram: const [],
            selectedMask: selected,
            imageSize: const Size(6000, 4000),
            onChange: (r, done) => setState(() {
              recipe = r;
              changes.add(done);
            }),
            onSelectMask: (i) => setState(() => selected = i),
            onReset: () => setState(() => reset = true),
            onDone: onDone,
            onCancelCrop: onCancelCrop,
          ),
        ),
      ),
    );
  }
}

Future<void> _enter(WidgetTester tester, int index, String value) async {
  await tester.enterText(find.byType(TextField).at(index), value);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'slider sends previews and one immutable commit, double-click resets',
    (tester) async {
      final host = _Host('edit', recipe: const {'unknown': 3});
      await host.mount(tester);
      final start =
          tester.getCenter(find.text('Exposure')) + const Offset(96, 0);
      final drag = await tester.startGesture(
        start,
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveBy(const Offset(20, 0));
      await tester.pump();
      expect(host.changes.last, false);
      final preview = host.recipe;
      await drag.moveBy(const Offset(25, 0));
      await drag.up();
      await tester.pumpAndSettle();
      expect(host.changes.where((done) => done), hasLength(1));
      expect(host.changes.last, true);
      expect(host.recipe['unknown'], 3);
      expect(host.recipe['exposure'], greaterThan(preview['exposure']));
      expect(() => host.recipe['exposure'] = 99, throwsUnsupportedError);
      await tester.tapAt(start);
      await tester.pump(const Duration(milliseconds: 70));
      await tester.tapAt(start);
      await tester.pumpAndSettle();
      expect(host.recipe['exposure'], 0);
    },
  );

  testWidgets('numeric precision, bounds, Escape and resets', (tester) async {
    final host = _Host('edit', recipe: const {'temperature': 20});
    await host.mount(tester);
    await _enter(tester, 0, '1.23');
    expect(host.recipe['exposure'], 1.23);
    await _enter(tester, 1, '215');
    expect(host.recipe['contrast'], 100);
    await tester.enterText(find.byType(TextField).first, '4');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(host.recipe['exposure'], 1.23);
    await tester.tap(find.byTooltip('Reset Light'));
    await tester.pumpAndSettle();
    expect(host.recipe['contrast'], 0);
    expect(host.recipe['temperature'], 20);
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(find.text('Exposure'), findsNothing);
    await tester.tap(find.text('Reset all edits'));
    expect(host.reset, true);
  });

  testWidgets('focus allows keyboard nudges and ignores invalid input', (
    tester,
  ) async {
    final host = _Host('edit');
    await host.mount(tester);
    await _enter(tester, 0, 'NaN');
    expect(host.changes, isEmpty);
    await tester.tap(find.byType(TextField).first);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(host.recipe['exposure'], .01);
  });

  testWidgets('mixer preserves previous bands and unrelated channels', (
    tester,
  ) async {
    const hue = [1, 2, 3, 4, 5, 6, 7, 8];
    final host = _Host(
      'edit',
      recipe: const {
        'hue': hue,
        'sat': [11],
      },
    );
    await host.mount(tester);
    await tester.tap(find.text('Color mixer'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Blue'));
    await tester.pump();
    await _enter(tester, 10, '-35');
    expect(host.recipe['hue'], [1, 2, 3, 4, 5, -35, 7, 8]);
    expect(host.recipe['sat'], [11]);
    expect(hue[5], 6);
  });

  testWidgets('curve adds, constrains a drag and removes points', (
    tester,
  ) async {
    final host = _Host('edit');
    await host.mount(tester);
    await tester.tap(find.text('Tone curve'));
    await tester.pumpAndSettle();
    final center = tester.getCenter(find.text('Tone curve')).translate(0, 108);
    await tester.tapAt(center);
    await tester.pump();
    expect(host.recipe['curve'], hasLength(3));
    final gesture = await tester.startGesture(
      center,
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(50, -100));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(host.recipe['curve'][1][1], 1);
    expect(host.changes.last, isTrue);
    await tester.tapAt(
      Offset(center.dx + 50, center.dy - 80),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    expect(host.recipe['curve'], [
      [0, 0],
      [1, 1],
    ]);
    await tester.tap(find.text('Red'));
    await tester.pumpAndSettle();
    await tester.tapAt(center);
    await tester.pumpAndSettle();
    expect(host.recipe['red'], hasLength(3));
    expect(host.recipe['curve'], hasLength(2));
    await tester.tap(find.byTooltip('Reset channel'));
    await tester.pumpAndSettle();
    expect(host.recipe['red'], hasLength(2));
  });

  testWidgets(
    'crop uses pixel aspect, keeps bounds ordered and transforms masks',
    (tester) async {
      final host = _Host(
        'crop',
        recipe: const {
          'masks': [
            {
              'type': 'brush',
              'points': [
                [.25, .5],
              ],
              'custom': 9,
            },
          ],
        },
      );
      await host.mount(tester);
      Future<void> chooseRatio(String ratio) async {
        await tester.tap(find.byTooltip('Choose aspect ratio'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(ratio).last);
        await tester.pumpAndSettle();
      }

      await chooseRatio('1:1');
      expect(host.recipe['crop'][0], closeTo(1 / 6, .0001));
      expect(find.text('4000 × 4000 px'), findsOneWidget);
      await chooseRatio('16:9');
      expect(find.text('6000 × 3375 px'), findsOneWidget);
      await chooseRatio('1:1');
      expect(find.text('4000 × 4000 px'), findsOneWidget);
      await _enter(tester, 0, '2.35');
      await _enter(tester, 2, '22');
      expect(host.recipe['angle'], 2.35);
      await tester.tap(find.byTooltip('Rotate right'));
      await tester.pumpAndSettle();
      expect(host.recipe['turns'], 1);
      expect(host.recipe['horizontal'], -22);
      expect(host.recipe['crop'][1], closeTo(1 / 6, .0001));
      expect(host.recipe['masks'][0]['points'], [
        [.5, .25],
      ]);
      expect(host.recipe['masks'][0]['custom'], 9);
      await tester.tap(find.byTooltip('Flip horizontal'));
      await tester.pumpAndSettle();
      expect(host.recipe['turns'], 3);
      expect(host.recipe['flip'], 1);
      expect(host.recipe['angle'], -2.35);
      expect(host.recipe['horizontal'], 22);
      await tester.tap(find.text('Crop boundaries'));
      await tester.pumpAndSettle();
      await _enter(tester, 6, '100');
      expect(host.recipe['crop'][1], lessThan(host.recipe['crop'][3]));
    },
  );

  testWidgets('mask lifecycle preserves unknown fields and other masks', (
    tester,
  ) async {
    final host = _Host(
      'mask',
      recipe: const {
        'masks': [
          {'type': 'radial', 'custom': 42},
        ],
      },
      selected: 0,
    );
    await host.mount(tester);
    await tester.tap(find.byTooltip('Add brush mask'));
    await tester.pumpAndSettle();
    expect(host.selected, 1);
    expect(host.recipe['masks'][1]['points'], isEmpty);
    await tester.tap(find.byTooltip('Change mask type'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Linear').last);
    await tester.pumpAndSettle();
    expect(host.recipe['masks'][1]['y2'], .25);
    final before = host.recipe;
    await tester.tap(find.text('Radial 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Invert'));
    await tester.pumpAndSettle();
    expect(host.recipe['masks'][0]['invert'], isTrue);
    expect(before['masks'][0]['invert'], isNull);
    expect(host.recipe['masks'][0]['custom'], 42);
    for (final n in [2, 1]) {
      await tester.tap(find.byTooltip('Delete mask $n'));
      await tester.pumpAndSettle();
    }
    expect(host.selected, -1);
    expect(host.recipe['masks'], isEmpty);
  });
  testWidgets('curve can be edited with keyboard only', (tester) async {
    final host = _Host('edit');
    await host.mount(tester);
    await tester.tap(find.text('Tone curve'));
    await tester.pumpAndSettle();
    final graph = find.byKey(const ValueKey('Tone curve graph'));
    Focus.of(tester.element(graph)).requestFocus();
    await tester.pumpAndSettle();

    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    await press(LogicalKeyboardKey.enter);
    expect(host.recipe['curve'][1], [.5, .5]);
    await press(LogicalKeyboardKey.arrowUp);
    await press(LogicalKeyboardKey.arrowRight);
    expect(host.recipe['curve'][1], [.5 + 1 / 255, .5 + 1 / 255]);
    await press(LogicalKeyboardKey.pageDown);
    await press(LogicalKeyboardKey.delete);
    expect(host.recipe['curve'], hasLength(3));
    await press(LogicalKeyboardKey.pageUp);
    await press(LogicalKeyboardKey.backspace);
    expect(host.recipe['curve'], [
      [0, 0],
      [1, 1],
    ]);
  });

  testWidgets(
    'compact inspector reflows and keeps the primary action reachable',
    (tester) async {
      const compact = Size(340, 542);
      for (final scale in [1.25, 2.0]) {
        final host = _Host('edit');
        await host.mount(tester, viewport: compact, textScale: scale);
        expect(find.text('Histogram'), findsOneWidget);
        expect(find.text('Waiting for preview'), findsNothing);
        await tester.tap(find.text('Histogram'));
        await tester.pumpAndSettle();
        expect(find.text('Waiting for preview'), findsOneWidget);
        await _enter(tester, 0, '0.75');
        expect(host.recipe['exposure'], .75);
        expect(tester.takeException(), isNull);

        for (final tool in ['crop', 'mask']) {
          var done = false;
          final editor = _Host(
            tool,
            recipe: const {
              'masks': [
                {'type': 'linear'},
              ],
            },
            selected: 0,
          );
          await editor.mount(
            tester,
            viewport: compact,
            textScale: scale,
            onDone: () => done = true,
            onCancelCrop: () {},
          );
          if (tool == 'mask') {
            await _enter(tester, 0, '42.7');
            expect(editor.recipe['masks'][0]['x'], closeTo(.427, .0001));
          }
          await tester.drag(
            find.byType(SingleChildScrollView),
            const Offset(0, -700),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('Done'));
          await tester.pumpAndSettle();
          expect(done, isTrue);
          expect(tester.takeException(), isNull);
        }
      }
    },
  );
}
