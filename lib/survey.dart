import 'package:flutter/material.dart' hide Viewport;
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'canvas.dart';
import 'chrome.dart';
import 'library/catalog.dart';
import 'preview.dart';

/// Coordinates are relative to the cropped native image. This keeps the same
/// subject centered without assuming matching aspect ratios, resolutions or DPI.
class AlignmentPoint {
  final double percent;
  final Offset center;
  AlignmentPoint(Viewport source, Size native, double dpr)
    : percent = source.zoom == 1 ? 0 : source.percent,
      center = source.zoom == 1
          ? Offset.zero
          : Offset(
                  source.pan.dx / native.width,
                  source.pan.dy / native.height,
                ) *
                (dpr * 100 / source.percent);
  void apply(Viewport target, Size native, double dpr) {
    target.zoom = (percent * target.actual / 100).clamp(1.0, target.ceiling);
    target.pan = target.zoom == 1
        ? Offset.zero
        : Offset(center.dx * native.width, center.dy * native.height) *
              (percent / 100 / dpr);
  }
}

/// Fixed comparison set: rejecting a candidate must not silently change either
/// pane, even in a live Picks/Unrated collection. Keep at most two RAWs warm.
class Survey extends StatefulWidget {
  final Catalog catalog;
  final List<int> ids;
  final String? worker;
  const Survey({
    super.key,
    required this.catalog,
    required this.ids,
    this.worker,
  });
  @override
  State<Survey> createState() => _SurveyState();
}

class _SurveyState extends State<Survey> {
  late final images = List.generate(
    2,
    (_) => Preview(executable: widget.worker),
  );
  final views = [Viewport(), Viewport()];
  final pending = <AlignmentPoint?>[null, null];
  final indices = [0, 1];
  int active = 1;
  bool linked = true;
  Photo item(int i) => widget.catalog.byId(widget.ids[indices[i]])!;
  @override
  void initState() {
    super.initState();
    for (int i = 0; i < 2; i++) {
      final view = views[i];
      view.addListener(() => _moved(views.indexOf(view)));
      images[i].addListener(_refresh);
      _load(i);
    }
  }

  void _load(int i) {
    final p = item(i);
    images[i].render(
      p.path,
      p.recipe,
      digest: p.digest,
      comparing: false,
      crop: false,
      edge: 1500,
    );
  }

  void _refresh() => setState(() {});
  void _moved(int side) {
    if (images[side].image == null) return;
    if (linked) {
      pending[1 - side] = AlignmentPoint(
        views[side],
        images[side].native,
        MediaQuery.devicePixelRatioOf(context),
      );
    }
    _refresh();
  }

  void _step(int direction) {
    var next = indices[1];
    do {
      next = (next + direction) % widget.ids.length;
    } while (next == indices[0]);
    if (next == indices[1]) return;
    if (linked) {
      _moved(0);
    } else {
      views[1].fit();
    }
    setState(() {
      indices[1] = next;
      active = 1;
      _load(1);
    });
  }

  void _promote() {
    setState(() {
      indices.insert(0, indices.removeLast());
      images.insert(0, images.removeLast());
      views.insert(0, views.removeLast());
      pending.insert(0, pending.removeLast());
      active = 1;
    });
  }

  void _rate(int side, {int? stars, int? flag}) {
    final p = item(side);
    if (stars != null) {
      widget.catalog.cull([p.id], stars: stars);
    } else {
      widget.catalog.cull([p.id], flag: flag!);
    }
    setState(() {
      active = side;
    });
  }

  void _toggle() {
    linked = !linked;
    if (linked) {
      _moved(active);
    } else {
      pending.fillRange(0, 2, null);
    }
    _refresh();
  }

  @override
  void dispose() {
    for (final image in images) {
      image.dispose();
    }
    for (final view in views) {
      view.dispose();
    }
    super.dispose();
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final n = int.tryParse(k.keyLabel);
    if (k == LogicalKeyboardKey.arrowLeft) {
      _step(-1);
    } else if (k == LogicalKeyboardKey.arrowRight) {
      _step(1);
    } else if (k == LogicalKeyboardKey.tab) {
      setState(() {
        active = 1 - active;
      });
    } else if (k == LogicalKeyboardKey.keyS) {
      _promote();
    } else if (k == LogicalKeyboardKey.keyL) {
      _toggle();
    } else if (k == LogicalKeyboardKey.keyZ) {
      views[active].toggleActual();
    } else if (k == LogicalKeyboardKey.keyF) {
      views[active].fit();
    } else if (k == LogicalKeyboardKey.keyD) {
      Navigator.pop(context, item(active).id);
    } else if (k == LogicalKeyboardKey.keyQ || k == LogicalKeyboardKey.escape) {
      Navigator.pop(context);
    } else if (n != null && n >= 0 && n <= 5) {
      _rate(active, stars: n);
    } else if (const {'P', 'X', 'U'}.contains(k.keyLabel)) {
      _rate(
        active,
        flag: k.keyLabel == 'P'
            ? 1
            : k.keyLabel == 'X'
            ? -1
            : 0,
      );
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Widget _button(
    String tip,
    IconData icon,
    VoidCallback? click, {
    bool on = false,
  }) => action(icon, tip, click, active: on, size: 17);
  Widget _canvas(int i) {
    final p = images[i], v = views[i];
    if (p.error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(p.error!, style: small),
        ),
      );
    }
    if (p.image == null) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    return LayoutBuilder(
      builder: (context, c) {
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final size = c.biggest;
        v.layout(size, p.native, dpr);
        pending[i]?.apply(v, p.native, dpr);
        pending[i] = null;
        final frame = v.layout(size, p.native, dpr);
        final visible = v.visible(size, p.native, frame);
        final long = p.image!.width > p.image!.height
            ? p.image!.width
            : p.image!.height;
        final needsTile =
            frame.longestSide * dpr > long && p.native.longestSide > long;
        final inspect =
            needsTile &&
            !visible.isEmpty &&
            visible.width * visible.height <= 16000000;
        p.inspect(inspect ? visible : null);
        final status = !needsTile
            ? ''
            : !inspect
            ? '  ·  overview'
            : p.detail?.bounds.intersect(visible) != visible
            ? '  ·  loading…'
            : '';
        return Stack(
          fit: StackFit.expand,
          children: [
            PhotoCanvas(
              key: ObjectKey(v),
              image: p.image!,
              before: null,
              viewport: v,
              recipe: item(i).recipe,
              tool: 'edit',
              mask: -1,
              change: (_, _) {},
              actualZoom: v.actual,
              native: p.native,
              frame: frame,
              detail: p.detail,
            ),
            if (v.zoom > 1 || p.inspectionError != null)
              Positioned(
                bottom: 14,
                left: 16,
                child: IgnorePointer(
                  child: Container(
                    color: Colors.black87,
                    padding: const EdgeInsets.all(6),
                    child: Text(
                      p.inspectionError ?? '${v.percent.round()}%$status',
                      style: text,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _pane(int i) {
    final p = item(i);
    final m = p.metadata;
    final settings = [
      if (m['camera'] != null) m['camera'],
      if (m['aperture'] != null) 'ƒ/${m['aperture']}',
      if (m['shutter'] != null) '${m['shutter']} s',
      if (m['iso'] != null) 'ISO ${m['iso']}',
    ].join('     ·     ');
    return Expanded(
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => setState(() {
          active = i;
        }),
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(color: active == i ? gold : border),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Row(
                  children: [
                    Text(
                      i == 0 ? 'REFERENCE' : 'CANDIDATE',
                      style: small.copyWith(
                        fontSize: 10,
                        letterSpacing: 1.4,
                        color: active == i ? gold : dust,
                      ),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Text(
                        p.name,
                        style: text,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    gap,
                    Text(
                      '${indices[i] + 1} / ${widget.ids.length}',
                      style: small,
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 5, 16, 6),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    settings,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: small,
                  ),
                ),
              ),
              Expanded(child: ClipRect(child: _canvas(i))),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 9),
                child: Row(
                  children: [
                    _button(
                      'Pick   P',
                      LucideIcons.flag,
                      () => _rate(i, flag: p.flag == 1 ? 0 : 1),
                      on: p.flag == 1,
                    ),
                    _button(
                      'Reject   X',
                      LucideIcons.ban,
                      () => _rate(i, flag: p.flag == -1 ? 0 : -1),
                      on: p.flag == -1,
                    ),
                    rule,
                    for (int j = 1; j <= 5; j++)
                      _button(
                        'Rate $j',
                        p.rating >= j
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        () => _rate(i, stars: p.rating == j ? 0 : j),
                        on: p.rating >= j,
                      ),
                    const Spacer(),
                    if (MediaQuery.sizeOf(context).width < 900)
                      _button(
                        'Develop',
                        LucideIcons.slidersHorizontal,
                        () => Navigator.pop(context, p.id),
                      )
                    else
                      TextButton(
                        onPressed: () => Navigator.pop(context, p.id),
                        child: const Text('Develop'),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Dialog.fullscreen(
    backgroundColor: base,
    child: Focus(
      autofocus: true,
      onKeyEvent: _key,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Column(
          children: [
            Row(
              children: [
                gap,
                const Icon(LucideIcons.columns2, color: gold, size: 17),
                gap,
                const Text('Compare photos', style: text),
                const Spacer(),
                _button(
                  'Previous candidate   ←',
                  LucideIcons.chevronLeft,
                  widget.ids.length > 2 ? () => _step(-1) : null,
                ),
                _button(
                  'Next candidate   →',
                  LucideIcons.chevronRight,
                  widget.ids.length > 2 ? () => _step(1) : null,
                ),
                rule,
                TextButton.icon(
                  onPressed: _promote,
                  icon: const Icon(LucideIcons.arrowLeftRight, size: 15),
                  label: const Text('Swap'),
                ),
                _button(
                  'Link zoom and pan   L',
                  linked ? LucideIcons.link : LucideIcons.unlink,
                  _toggle,
                  on: linked,
                ),
                TextButton(
                  onPressed: () => views[active].fit(),
                  child: const Text('Fit'),
                ),
                TextButton(
                  onPressed: () => views[active].setZoom(views[active].actual),
                  child: const Text('100%'),
                ),
                rule,
                _button(
                  'Close   Esc',
                  LucideIcons.x,
                  () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(child: Row(children: [_pane(0), gap, _pane(1)])),
            const Padding(
              padding: EdgeInsets.only(top: 12, bottom: 4),
              child: Text(
                'Tab   Switch side         ← →   Browse candidates         S   Swap         L   Link         Z   Actual pixels         0–5   Rate         P / X / U   Flag         D   Develop',
                style: small,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
