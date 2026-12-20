import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plus2stop/chrome.dart';
import 'package:plus2stop/edits.dart';
import 'package:plus2stop/looks/browser.dart';
import 'package:plus2stop/looks/catalog.dart';
import 'package:plus2stop/preview.dart';

ui.Image pixel(int size) {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawColor(Colors.amber, BlendMode.src);
  final picture = recorder.endRecording();
  final image = picture.toImageSync(size, size);
  picture.dispose();
  return image;
}

void main() {
  testWidgets(
    'browser tries on keyboard and pointer, cancels, applies, adjusts once, saves, stars, reopens and undoes',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync('lf-shelf-');
      final path = '${dir.path}/history.db';
      var book = EditBook.open(path);
      final preview = Preview();
      addTearDown(() {
        preview.dispose();
        book.dispose();
        dir.deleteSync(recursive: true);
      });
      final h = History(book, 1, {'exposure': .31});
      final start = h.index;
      var current = h.value;
      LookDefinition? candidate;
      await tester.pumpWidget(
        MaterialApp(
          theme: darkTheme(),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, set) {
                void apply(Recipe recipe) {
                  set(() {
                    candidate = null;
                    current = recipe;
                    h.add('edit', recipe);
                  });
                }

                return LookBrowser(
                  book: book,
                  preview: preview,
                  path: 'one',
                  digest: null,
                  recipe: current,
                  onPreview: (l) => candidate = l,
                  onApply: (l) {
                    book.used(l.id);
                    apply(applyLook(current, l));
                  },
                  onRemove: () => apply(removeLook(current)),
                  onAmount: (v, done) {
                    final adjusted = setAmount(current, v);
                    if (done) {
                      apply(adjusted);
                    } else {
                      set(() => current = adjusted);
                    }
                  },
                  onClose: () {},
                  onSave: () => set(() => book.save(null, 'Custom', current)),
                  onDelete: (l) => set(() => book.remove(null, l.name)),
                );
              },
            ),
          ),
        ),
      );
      await tester.pump();
      Future<void> key(LogicalKeyboardKey k) async {
        await tester.sendKeyEvent(k);
        await tester.pump();
      }

      await key(LogicalKeyboardKey.arrowDown);
      expect(candidate?.id, 'silver');
      await key(LogicalKeyboardKey.arrowRight);
      expect(candidate?.id, 'soft-skin');
      await key(LogicalKeyboardKey.escape);
      expect(candidate, isNull);
      final mouse = await tester.createGesture(
        kind: ui.PointerDeviceKind.mouse,
      );
      await mouse.addPointer();
      await mouse.moveTo(
        tester.getCenter(find.text('Silver print')) - const Offset(0, 42),
      );
      await tester.pump(const Duration(milliseconds: 120));
      expect(candidate?.id, 'silver');
      await mouse.moveTo(const Offset(620, 40));
      await tester.pump();
      expect(candidate, isNull);
      expect(h.index, start);
      await mouse.removePointer();
      await tester.tap(find.byTooltip('Star Silver print'));
      await tester.pump();
      await tester.tap(find.text('Favorites'));
      await tester.pump();
      expect(find.text('Silver print'), findsOneWidget);
      await key(LogicalKeyboardKey.enter);
      expect(h.index, start + 1);
      expect(current['look']['id'], 'silver');
      final slider = find.byType(Slider);
      final drag = await tester.startGesture(tester.getCenter(slider));
      await drag.moveBy(const Offset(-20, 0));
      await tester.pump();
      await drag.moveBy(const Offset(12, 0));
      await tester.pump();
      await drag.up();
      await tester.pump();
      expect(h.index, start + 2);
      final amount = current['look']['amount'];
      expect(amount, lessThan(100));
      await tester.tap(find.text('Save look'));
      await tester.pump();
      expect(find.text('Custom'), findsOneWidget);
      await tester.tap(find.text('Remove look'));
      await tester.pump();
      expect(current, {'exposure': .31});
      await tester.enterText(find.byType(TextField), 'nonesuch');
      await tester.pump();
      expect(find.textContaining('No looks'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'noir');
      await tester.pump();
      await tester.tap(find.text('Hard Noir'));
      await tester.pump();
      expect(current['look']['id'], 'hard-noir');
      await tester.pumpWidget(const SizedBox());
      book.dispose();
      book = EditBook.open(path);
      expect(book.favoriteIds, ['silver']);
      expect(book.customLooks.single.amount, amount);
      final reopened = History(book, 1, current);
      reopened.index--;
      expect(reopened.value, {'exposure': .31});
      reopened.index--;
      expect(reopened.value['look']['amount'], amount);
    },
  );

  testWidgets(
    'proof cache defers to canvas, bounds memory, discards old photo and recovers from one error',
    (tester) async {
      bool busy = true;
      final first = Completer<ui.Image>();
      int calls = 0;
      final cache = ProofCache(
        (job) async {
          calls++;
          if (calls == 1) return first.future;
          if (calls == 2) throw const FormatException('missing');
          return pixel(4);
        },
        () => busy,
        limit: 64,
      );
      final shown = <String>[];
      void add(String id) => cache.request(id, {}, (image) {
        shown.add(image == null ? 'error' : id);
        image?.dispose();
      });
      add('old');
      await tester.pump(const Duration(milliseconds: 40));
      expect(calls, 0);
      busy = false;
      await tester.pump(const Duration(milliseconds: 40));
      expect(calls, 1);
      cache.clear();
      add('failure');
      add('second');
      add('third');
      first.complete(pixel(4));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 4));
      }
      expect(shown, ['error', 'second', 'third']);
      expect(cache.bytes, 64);
      add('third');
      expect(calls, 4);
      expect(shown.last, 'third');
      cache.clear();
      expect(
        ProofCache.key({'path': '1'}),
        isNot(ProofCache.key({'path': '2'})),
      );
    },
  );

  testWidgets(
    'only visible rows request work and rapid switches never paint stale proofs',
    (tester) async {
      final book = EditBook.open(':memory:');
      final old = Completer<ui.Image>();
      final requested = <String>[];
      final preview = Preview(
        cache: ProofCache((req) async {
          requested.add(req['path']);
          if (req['path'] == 'one') return old.future;
          return pixel(5);
        }, () => false),
      );
      addTearDown(() {
        book.dispose();
        preview.dispose();
      });
      Future<void> open(String name) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 430,
              child: LookBrowser(
                key: ValueKey(name),
                book: book,
                preview: preview,
                path: name,
                digest: name,
                recipe: const {},
                onPreview: (_) {},
                onApply: (_) {},
                onAmount: (a, b) {},
                onRemove: () {},
                onSave: () {},
                onClose: () {},
                onDelete: (_) {},
              ),
            ),
          ),
        ),
      );
      await open('one');
      await tester.pump(const Duration(milliseconds: 5));
      expect(preview.proofs.pending, inInclusiveRange(2, 10));
      await open('two');
      old.complete(pixel(8));
      for (var i = 0; i < 14; i++) {
        await tester.pump(const Duration(milliseconds: 5));
      }
      expect(requested.where((p) => p == 'one'), hasLength(1));
      expect(requested.length, lessThan(13));
      final images = tester.widgetList<RawImage>(find.byType(RawImage));
      expect(images, isNotEmpty);
      expect(images.every((e) => e.image!.width == 5), isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
