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
  final Widget Function(BuildContext context, Photo active)? headerBuilder;
  final VoidCallback? onLibrary, onHelp;
  final ValueChanged<Photo>? onExport;
  const Survey({
    super.key,
    required this.catalog,
    required this.ids,
    this.worker,
    this.headerBuilder,
    this.onLibrary,
    this.onHelp,
    this.onExport,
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
  // Keep the filmstrip in the original order when a rating changes the
  // underlying filter. Do not rebuild an entire shoot on every pan event.
  late final photos = [for (final id in widget.ids) widget.catalog.byId(id)!];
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
    if (widget.ids.length == 2) {
      // A two-image comparison has no alternative candidate.
      setState(() => active = 1 - active);
      return;
    }
    var next = indices[1];
    do {
      next = (next + direction) % widget.ids.length;
    } while (next == indices[0]);
    _select(next);
  }

  void _select(int next) {
    if (indices.contains(next)) {
      setState(() => active = indices.indexOf(next));
      return;
    }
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
      photos[indices[side]] = item(side);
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
    final keyboard = HardwareKeyboard.instance;
    if (e is! KeyDownEvent || keyboard.isAltPressed) {
      return KeyEventResult.ignored;
    }
    final k = e.logicalKey;
    if (keyboard.isControlPressed || keyboard.isMetaPressed) {
      if (keyboard.isShiftPressed &&
          k == LogicalKeyboardKey.keyE &&
          widget.onExport != null) {
        widget.onExport!(item(active));
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    final n = int.tryParse(k.keyLabel);
    if (k == LogicalKeyboardKey.keyG && widget.onLibrary != null) {
      Navigator.pop(context);
      widget.onLibrary!();
    } else if (widget.onHelp != null &&
        (e.character == '?' ||
            keyboard.isShiftPressed && k == LogicalKeyboardKey.slash)) {
      widget.onHelp!();
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      _step(-1);
    } else if (k == LogicalKeyboardKey.arrowRight) {
      _step(1);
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

  Widget _canvas(int i) {
    final p = images[i], v = views[i];
    if (p.error != null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.imageOff, size: 28, color: dust),
              const SizedBox(height: 12),
              Text(
                'Preview unavailable',
                style: text.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(p.error!, textAlign: TextAlign.center, style: small),
              if (item(i).digest != null) ...[
                const SizedBox(height: 12),
                action(LucideIcons.refreshCw, 'Reload this photo', () {
                  p.clear();
                  _load(i);
                  _refresh();
                }, label: 'Try again'),
              ],
            ],
          ),
        ),
      );
    }
    if (p.image == null) {
      return const Center(
        child: SizedBox.square(
          dimension: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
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
            if (active == i)
              Positioned.fromRect(
                rect: frame.inflate(4).intersect(Offset.zero & size),
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: accent, width: 2),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
            if (v.zoom > 1 || p.inspectionError != null)
              Positioned(
                bottom: 14,
                left: 16,
                right: 16,
                child: IgnorePointer(
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.black87,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Text(
                        p.inspectionError ?? '${v.percent.round()}%$status',
                        style: small.copyWith(color: ink),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _heading(int i, bool compact) {
    final p = item(i);
    final m = p.metadata;
    final current = active == i;
    final name = i == 0 ? 'Reference' : 'Candidate';
    final details = [
      if (m['camera'] != null) m['camera'],
      if (m['aperture'] != null) 'ƒ/${m['aperture']}',
      if (m['shutter'] != null) '${m['shutter']} s',
      if (m['iso'] != null) 'ISO ${m['iso']}',
    ].join('   ·   ');
    final filename = Text(
      p.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: text.copyWith(color: dust),
    );
    final large = MediaQuery.textScalerOf(context).scale(15) > 20;
    final label = [
      'Select $name',
      p.name,
      '${indices[i] + 1} of ${photos.length}',
      if (details.isNotEmpty) details,
      '${p.rating} stars',
      if (p.flag != 0) p.flag == 1 ? 'Picked' : 'Rejected',
    ].join(', ');
    return Padding(
      padding: EdgeInsets.fromLTRB(
        compact ? 8 : 20,
        compact ? 4 : 18,
        compact ? 8 : 20,
        0,
      ),
      child: Tooltip(
        message: [p.path, if (details.isNotEmpty) details].join('\n'),
        excludeFromSemantics: true,
        child: Semantics(
          label: label,
          selected: current,
          button: true,
          child: TextButton(
            onPressed: () => setState(() => active = i),
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, 48),
            ),
            child: ExcludeSemantics(
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          flex: large ? 1 : 0,
                          child: Text(
                            name,
                            style: text.copyWith(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (!large) ...[
                          SizedBox(width: compact ? 10 : 22),
                          Expanded(child: filename),
                        ] else
                          const SizedBox(width: 8),
                        if (current) ...[
                          const SizedBox(width: 8),
                          const Icon(
                            LucideIcons.circleCheck,
                            size: 19,
                            color: accent,
                          ),
                          if (!large || !compact) ...[
                            const SizedBox(width: 6),
                            Text(
                              'Active',
                              style: text.copyWith(fontWeight: FontWeight.w500),
                            ),
                          ],
                        ],
                      ],
                    ),
                    if (large) filename,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _zoom(int i) {
    final view = views[i];
    return PopupMenuButton<bool>(
      tooltip: 'Zoom ${item(i).name}',
      initialValue: view.zoom == 1,
      onSelected: (fit) {
        setState(() => active = i);
        if (fit) {
          view.fit();
        } else {
          view.setZoom(view.actual);
        }
      },
      itemBuilder: (_) => const [
        PopupMenuItem(value: true, child: Text('Fit     F')),
        PopupMenuItem(value: false, child: Text('100%     Z')),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              view.zoom == 1 ? 'Fit' : '${view.percent.round()}%',
              style: text,
            ),
            const SizedBox(width: 4),
            const Icon(LucideIcons.chevronDown, size: 16),
          ],
        ),
      ),
    );
  }

  Widget _controls(int i, bool compact) {
    final p = item(i);
    final rating = RatingBar(
      photo: p,
      rate: (value) => _rate(i, stars: value),
      flag: (value) => _rate(i, flag: value),
    );
    final edit = Tooltip(
      message: 'Open ${p.name} in Develop   D',
      child: OutlinedButton.icon(
        onPressed: () => Navigator.pop(context, p.id),
        icon: const Icon(LucideIcons.slidersHorizontal, size: 18),
        label: const Text('Edit'),
      ),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        compact ? 10 : 22,
        0,
        compact ? 10 : 28,
        compact ? 6 : 30,
      ),
      child: compact
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(child: rating),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [_zoom(i), edit],
                ),
              ],
            )
          : Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _zoom(i),
                  ),
                ),
                rating,
                Expanded(
                  child: Align(alignment: Alignment.centerRight, child: edit),
                ),
              ],
            ),
    );
  }

  Widget _pane(int i, bool compact) {
    return Expanded(
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) {
          if (active != i) setState(() => active = i);
        },
        child: Column(
          children: [
            _heading(i, compact),
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: compact ? 0 : 6),
                child: ClipRect(child: _canvas(i)),
              ),
            ),
            _controls(i, compact),
          ],
        ),
      ),
    );
  }

  Widget _toolbar(double width, double scale) {
    final compact = width < 780 * scale;
    final buttonStyle = OutlinedButton.styleFrom(
      backgroundColor: linked ? ink : null,
      foregroundColor: linked ? canvasMatte : ink,
      iconColor: linked ? canvasMatte : ink,
    );
    return Container(
      constraints: const BoxConstraints(minHeight: 64),
      padding: EdgeInsets.symmetric(
        horizontal: width < 1000 ? 16 : 28,
        vertical: 6,
      ),
      color: const Color(0xff18181a),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Compare photos',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.copyWith(fontSize: 20, fontWeight: FontWeight.w600),
            ),
          ),
          if (compact) ...[
            action(
              linked ? LucideIcons.link2 : LucideIcons.unlink,
              'Link zoom and pan   L',
              _toggle,
              active: linked,
            ),
            gap,
            action(
              LucideIcons.arrowLeftRight,
              'Swap reference and candidate   S',
              _promote,
            ),
          ] else ...[
            Tooltip(
              message: 'Link zoom and pan   L',
              child: Semantics(
                toggled: linked,
                child: OutlinedButton.icon(
                  style: buttonStyle,
                  onPressed: _toggle,
                  icon: Icon(
                    linked ? LucideIcons.link2 : LucideIcons.unlink,
                    size: 19,
                  ),
                  label: Text(linked ? 'Linked zoom' : 'Link zoom'),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Tooltip(
              message: 'Swap reference and candidate   S',
              child: OutlinedButton.icon(
                onPressed: _promote,
                icon: const Icon(LucideIcons.arrowLeftRight, size: 19),
                label: const Text('Swap sides'),
              ),
            ),
          ],
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: Tooltip(
                message: 'Close comparison   Esc',
                child: FilledButton.icon(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(LucideIcons.check, size: 18),
                  label: const Text('Done'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(15) / 15;
    return Dialog.fullscreen(
      backgroundColor: canvasMatte,
      child: Focus(
        autofocus: true,
        onKeyEvent: _key,
        child: LayoutBuilder(
          builder: (context, bounds) {
            final compact = bounds.maxWidth < 1160 || scale > 1.35;
            return Column(
              children: [
                if (widget.headerBuilder != null)
                  widget.headerBuilder!(context, item(active)),
                _toolbar(bounds.maxWidth, scale),
                Expanded(
                  child: Row(
                    children: [
                      _pane(0, compact),
                      const VerticalDivider(
                        width: 1,
                        thickness: 1,
                        color: border,
                      ),
                      _pane(1, compact),
                    ],
                  ),
                ),
                Filmstrip(
                  currentIndex: indices[active],
                  photos: photos,
                  onOpen: (p) => _select(widget.ids.indexOf(p.id)),
                  previous: () => _step(-1),
                  next: () => _step(1),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
