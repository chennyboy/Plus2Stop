import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'edits.dart';
import 'preview.dart';

class Viewport extends ChangeNotifier {
  double zoom = 1;
  Offset pan = Offset.zero;
  double split = .5;
  double actual = 1;
  double get ceiling => math.max(16, actual * 4);
  double get percent => 100 * zoom / actual;
  Rect layout(Size size, Size pixels, double dpr) {
    final fitScale = math
        .min(
          (size.width - 44) / pixels.width,
          (size.height - 38) / pixels.height,
        )
        .clamp(.00001, 1 / dpr);
    final next = 1 / (fitScale * dpr);
    if (zoom > 1 && next != actual) {
      zoom = math.max(1, zoom * next / actual);
      if (zoom == 1) pan = Offset.zero;
    }
    actual = next;
    final extent = pixels * (fitScale * zoom);
    pan = _bounded(pan, extent, size);
    final origin =
        (size.center(Offset.zero) + pan - extent.center(Offset.zero)) * dpr;
    return (Offset(origin.dx.roundToDouble(), origin.dy.roundToDouble()) /
            dpr) &
        extent;
  }

  Rect visible(Size size, Size pixels, Rect frame) {
    final a = _unit(frame, Offset.zero),
        b = _unit(frame, size.bottomRight(Offset.zero));
    return Rect.fromLTRB(
      (pixels.width * a.dx).floorToDouble(),
      (pixels.height * a.dy).floorToDouble(),
      (pixels.width * b.dx).ceilToDouble(),
      (pixels.height * b.dy).ceilToDouble(),
    );
  }

  Offset _bounded(Offset next, Size frame, Size viewport) {
    if (zoom <= 1) return Offset.zero;
    final dx = math.max(0.0, (frame.width - viewport.width) / 2 + 22);
    final dy = math.max(0.0, (frame.height - viewport.height) / 2 + 19);
    return Offset(next.dx.clamp(-dx, dx), next.dy.clamp(-dy, dy));
  }

  void toggleActual() => zoom > 1 ? fit() : setZoom(actual);
  void fit() {
    zoom = 1;
    pan = Offset.zero;
    notifyListeners();
  }

  void setZoom(double scale, [Offset focal = Offset.zero]) {
    scale = scale.clamp(1.0, ceiling);
    pan = scale == 1 ? Offset.zero : focal + (pan - focal) * (scale / zoom);
    zoom = scale;
    notifyListeners();
  }

  void move(Offset delta, Size frame, Size viewport) {
    pan = _bounded(pan + delta, frame, viewport);
    notifyListeners();
  }

  void divide(double x) {
    split = x.clamp(.03, .97);
    notifyListeners();
  }
}

double _v(dynamic value, [double fallback = 0]) =>
    value is num ? value.toDouble() : fallback;
Rect cropOf(Recipe data) {
  final c = data['crop'] as List?;
  return c == null
      ? const Rect.fromLTRB(0, 0, 1, 1)
      : Rect.fromLTRB(_v(c[0]), _v(c[1]), _v(c[2]), _v(c[3]));
}

Rect fromUnit(Rect crop, Rect r) => Rect.fromLTRB(
  r.left + crop.left * r.width,
  r.top + crop.top * r.height,
  r.left + crop.right * r.width,
  r.top + crop.bottom * r.height,
);
Offset _project(Rect rect, double x, double y) =>
    rect.topLeft + Offset(x * rect.width, y * rect.height);
Offset _unit(Rect rect, Offset cursor) => Offset(
  ((cursor.dx - rect.left) / rect.width).clamp(0, 1),
  ((cursor.dy - rect.top) / rect.height).clamp(0, 1),
);

class PhotoCanvas extends StatefulWidget {
  final ui.Image image;
  final ui.Image? before;
  final Viewport viewport;
  final Recipe recipe;
  final String tool;
  final int mask;
  final double actualZoom;
  final Rect? frame;
  final Detail? detail;
  final Size? native;
  final bool peek;
  final void Function(Recipe, bool) change;
  final ValueChanged<Offset>? onNeutral;
  const PhotoCanvas({
    super.key,
    required this.image,
    required this.before,
    required this.viewport,
    required this.tool,
    required this.mask,
    required this.recipe,
    required this.change,
    required this.actualZoom,
    this.onNeutral,
    this.frame,
    this.detail,
    this.native,
    this.peek = false,
  });
  @override
  State<PhotoCanvas> createState() => _PhotoCanvasState();
}

class _PhotoCanvasState extends State<PhotoCanvas> {
  Offset? _start;
  Offset? _pointer;
  int _handle = 0;
  Rect _initial = Rect.zero;
  Recipe? _drag;
  bool _split = false, _nearSplit = false;
  double _trackpadScale = 1;
  Recipe? get mask {
    final masks = widget.recipe['masks'] as List?;
    return widget.tool == 'mask' &&
            widget.mask >= 0 &&
            masks != null &&
            widget.mask < masks.length
        ? masks[widget.mask] as Recipe
        : null;
  }

  void _startDrag(Offset cursor, Rect r, Size size) {
    _split =
        !widget.peek &&
        widget.before != null &&
        (cursor.dx - size.width * widget.viewport.split).abs() < 20;
    if (_split || !r.inflate(10).contains(cursor)) return;
    _start = _unit(r, cursor);
    _drag = null;
    if (widget.tool == 'crop') {
      _initial = cropOf(widget.recipe);
      final c = fromUnit(_initial, r);
      _handle = (cursor.dx - c.left).abs() < 16
          ? 1
          : (cursor.dx - c.right).abs() < 16
          ? 2
          : 0;
      _handle |= (cursor.dy - c.top).abs() < 16
          ? 4
          : (cursor.dy - c.bottom).abs() < 16
          ? 8
          : 0;
      if (_handle == 0 && !c.contains(cursor)) {
        _handle = 16;
      }
    } else if (mask != null) {
      final m = mask!;
      final center = _project(r, _v(m['x'], .5), _v(m['y'], .5));
      final end = _project(r, _v(m['x2'], .5), _v(m['y2'], .25));
      if (m['type'] == 'linear') {
        _handle = (cursor - end).distance < (cursor - center).distance ? 1 : 0;
      } else if (m['type'] == 'radial') {
        _handle =
            ((cursor - center).distance - r.shortestSide * _v(m['radius'], .3))
                    .abs() <
                14
            ? 2
            : 0;
      } else {
        _handle = 3;
        _draw(cursor, r, size, Offset.zero);
      }
    }
  }

  void _draw(Offset cursor, Rect r, Size size, Offset delta) {
    if (_split) {
      widget.viewport.divide(cursor.dx / size.width);
      return;
    }
    final point = _unit(r, cursor);
    final start = _start;
    if (start == null) return;
    if (widget.tool == 'crop') {
      var c = _initial;
      if (_handle == 0) {
        c = c.shift(
          Offset(
            (point.dx - start.dx).clamp(-c.left, 1 - c.right),
            (point.dy - start.dy).clamp(-c.top, 1 - c.bottom),
          ),
        );
      } else if (_handle == 16) {
        c = Rect.fromPoints(point, start);
        if (c.width < .025 || c.height < .025) return;
      } else {
        c = Rect.fromLTRB(
          _handle & 1 != 0 ? point.dx.clamp(0, c.right - .02) : c.left,
          _handle & 4 != 0 ? point.dy.clamp(0, c.bottom - .02) : c.top,
          _handle & 2 != 0 ? point.dx.clamp(c.left + .02, 1) : c.right,
          _handle & 8 != 0 ? point.dy.clamp(c.top + .02, 1) : c.bottom,
        );
      }
      _drag = {
        ...widget.recipe,
        'crop': [c.left, c.top, c.right, c.bottom],
      };
    } else if (mask != null) {
      final items = List<dynamic>.of((_drag ?? widget.recipe)['masks']);
      final m = Map<String, dynamic>.from(items[widget.mask]);
      if (_handle == 3) {
        final points = List<dynamic>.of(m['points'] ?? []);
        if (points.isNotEmpty && _drag != null) {
          final prev = points.last;
          if ((_project(r, _v(prev[0]), _v(prev[1])) - cursor).distance < 2) {
            return;
          }
        }
        if (points.isNotEmpty && _drag == null) {
          m['breaks'] = [...?(m['breaks'] as List?), points.length];
        }
        points.add([
          double.parse(point.dx.toStringAsFixed(6)),
          double.parse(point.dy.toStringAsFixed(6)),
        ]);
        m['points'] = points;
      } else if (_handle == 2) {
        m['radius'] =
            ((cursor - _project(r, _v(m['x']), _v(m['y']))).distance /
                    r.shortestSide)
                .clamp(.01, 1.0);
      } else {
        m[_handle == 1 ? 'x2' : 'x'] = point.dx;
        m[_handle == 1 ? 'y2' : 'y'] = point.dy;
      }
      items[widget.mask] = m;
      _drag = {...widget.recipe, 'masks': items};
    } else {
      widget.viewport.move(delta, r.size, size);
      return;
    }
    widget.change(_drag!, false);
  }

  void _finish() {
    if (_drag != null) {
      widget.change(_drag!, true);
    }
    _start = null;
    _drag = null;
    _split = false;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final size = box.biggest;
      final view = widget.viewport;
      final scale =
          math.min(
            (size.width - 44) / widget.image.width,
            (size.height - 38) / widget.image.height,
          ) *
          view.zoom;
      final frame =
          widget.frame ??
          Rect.fromCenter(
            center: size.center(Offset.zero) + view.pan,
            width: widget.image.width * scale,
            height: widget.image.height * scale,
          );
      final comparing = !widget.peek && widget.before != null;
      final draw =
          widget.tool == 'crop' || mask != null || widget.onNeutral != null;
      return ClipRect(
        child: MouseRegion(
          cursor: comparing && (_nearSplit || _split)
              ? SystemMouseCursors.resizeColumn
              : draw
              ? SystemMouseCursors.precise
              : view.zoom > 1
              ? SystemMouseCursors.grab
              : SystemMouseCursors.zoomIn,
          onHover: (e) {
            final hit =
                comparing &&
                (e.localPosition.dx - size.width * view.split).abs() < 20;
            if (hit != _nearSplit) setState(() => _nearSplit = hit);
            if (mask?['type'] == 'brush') {
              setState(() => _pointer = e.localPosition);
            }
          },
          onExit: (_) {
            if (_pointer != null) setState(() => _pointer = null);
          },
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerSignal: (e) {
              if (e is PointerScrollEvent) {
                view.setZoom(
                  view.zoom * math.exp(-e.scrollDelta.dy * .0019),
                  e.localPosition - size.center(Offset.zero),
                );
              }
            },
            // A trackpad gesture reports scale since the beginning of the
            // gesture. Apply only the incremental change about the pointer.
            onPointerPanZoomStart: (_) => _trackpadScale = 1,
            onPointerPanZoomUpdate: (e) {
              if (e.scale > 0 && e.scale != _trackpadScale) {
                view.setZoom(
                  view.zoom * e.scale / _trackpadScale,
                  e.localPosition - size.center(Offset.zero),
                );
                _trackpadScale = e.scale;
              }
              if (view.zoom > 1 && e.panDelta != Offset.zero) {
                view.move(e.panDelta, frame.size, size);
              }
            },
            onPointerDown: (e) {
              if (e.buttons == kPrimaryButton) {
                if (widget.onNeutral != null) {
                  if (frame.contains(e.localPosition)) {
                    widget.onNeutral!(_unit(frame, e.localPosition));
                  }
                  return;
                }
                _startDrag(e.localPosition, frame, size);
              }
            },
            onPointerMove: (e) {
              if (e.buttons == kMiddleMouseButton) {
                view.move(e.delta, frame.size, size);
              } else if (e.buttons == kPrimaryButton) {
                _draw(e.localPosition, frame, size, e.delta);
              }
            },
            onPointerCancel: (_) => _finish(),
            onPointerUp: (_) => _finish(),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onDoubleTapDown: draw
                  ? null
                  : (d) {
                      view.setZoom(
                        view.zoom > 1 ? 1 : widget.actualZoom,
                        d.localPosition - size.center(Offset.zero),
                      );
                    },
              child: CustomPaint(
                size: size,
                painter: _PhotoPainter(
                  widget.peek ? widget.before ?? widget.image : widget.image,
                  widget.peek ? null : widget.before,
                  widget.detail,
                  widget.native,
                  widget.peek,
                  frame,
                  view.split,
                  widget.tool == 'crop' ? cropOf(widget.recipe) : null,
                  mask,
                  _pointer,
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _PhotoPainter extends CustomPainter {
  final ui.Image image;
  final ui.Image? before;
  final Detail? detail;
  final Size? native;
  final bool peek;
  final Rect frame;
  final double split;
  final Rect? crop;
  final Recipe? mask;
  final Offset? cursor;
  _PhotoPainter(
    this.image,
    this.before,
    this.detail,
    this.native,
    this.peek,
    this.frame,
    this.split,
    this.crop,
    this.mask,
    this.cursor,
  );
  @override
  void paint(Canvas canvas, Size size) {
    if (frame.isEmpty) return;
    final pen = Paint()
      ..color = Colors.white
      ..strokeWidth = 1;
    final shadow = Paint()
      ..color = Colors.black54
      ..strokeWidth = 3;
    void paintPhoto(ui.Image img, ui.Image? tile) {
      void draw(ui.Image source, Rect dest) => canvas.drawImageRect(
        source,
        Rect.fromLTWH(0, 0, source.width.toDouble(), source.height.toDouble()),
        dest,
        Paint()..filterQuality = FilterQuality.medium,
      );
      final n = native;
      if (n == null || tile == null) {
        draw(img, frame);
        return;
      }
      final r = detail!.bounds;
      final dest = fromUnit(
        Rect.fromLTRB(
          r.left / n.width,
          r.top / n.height,
          r.right / n.width,
          r.bottom / n.height,
        ),
        frame,
      );
      canvas.save();
      canvas.clipRect(dest, clipOp: ui.ClipOp.difference, doAntiAlias: false);
      draw(img, frame);
      canvas.restore();
      draw(tile, dest);
    }

    canvas.drawShadow(Path()..addRect(frame), Colors.black, 5, true);
    if (before != null) {
      canvas.save();
      canvas.clipRect(
        Rect.fromLTRB(size.width * split, 0, size.width, size.height),
      );
    }
    paintPhoto(image, peek ? detail?.before : detail?.image);
    if (before != null) {
      canvas.restore();
      final x = size.width * split;
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, x, size.height));
      paintPhoto(before!, detail?.before);
      canvas.restore();
      final a = Offset(x, 0), b = Offset(x, size.height);
      canvas.drawLine(a, b, shadow);
      canvas.drawLine(a, b, pen);
      final mid = Offset(x, size.height / 2);
      canvas.drawCircle(mid, 13, pen);
      for (final sign in [-1, 1]) {
        canvas.drawLine(
          mid + Offset(sign * 6, -0.0),
          mid + Offset(sign * 3, -3),
          shadow,
        );
        canvas.drawLine(
          mid + Offset(sign * 6, 0),
          mid + Offset(sign * 3, 3),
          shadow,
        );
      }
    }
    if (crop != null) {
      final rect = fromUnit(crop!, frame);
      canvas.drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(frame)
          ..addRect(rect),
        Paint()..color = Colors.black54,
      );
      canvas.drawRect(rect, pen..style = PaintingStyle.stroke);
      pen.color = Colors.white54;
      for (final f in [1 / 3, 2 / 3]) {
        canvas.drawLine(_project(rect, f, 0), _project(rect, f, 1), pen);
        canvas.drawLine(_project(rect, 0, f), _project(rect, 1, f), pen);
      }
      pen
        ..color = Colors.white
        ..strokeWidth = 3;
      for (final x in [0.0, 1.0]) {
        for (final y in [0.0, 1.0]) {
          final o = _project(rect, x, y);
          canvas.drawLine(o, o + Offset(x == 0 ? 16 : -16, 0), pen);
          canvas.drawLine(o, o + Offset(0, y == 0 ? 16 : -16), pen);
        }
      }
    }
    final m = mask;
    if (m == null) return;
    final center = _project(frame, _v(m['x'], .5), _v(m['y'], .5));
    void pin(Offset at) {
      canvas.drawCircle(at, 7, shadow..style = PaintingStyle.fill);
      canvas.drawCircle(at, 5, pen..style = PaintingStyle.fill);
    }

    final radius = frame.shortestSide * _v(m['radius'], .3);
    canvas.save();
    canvas.clipRect(frame);
    switch (m['type']) {
      case 'linear':
        final end = _project(frame, _v(m['x2'], .5), _v(m['y2'], .25));
        final tangent = Offset.fromDirection(
          (center - end).direction + math.pi / 2,
          frame.longestSide * 2,
        );
        for (final p in [center, end]) {
          canvas.drawLine(
            p - tangent,
            p + tangent,
            pen..color = Colors.white60,
          );
        }
        canvas.drawLine(center, end, shadow);
        canvas.drawLine(center, end, pen..color = Colors.white);
        pin(center);
        pin(end);
      case 'brush':
        final overlay = Paint()..color = const Color(0x60f68354);
        final path = Path();
        final starts = <int>{0, ...?(m['breaks'] as List?)?.cast<int>()};
        final points = m['points'] as List? ?? [];
        for (int i = 0; i < points.length; i++) {
          final point = points[i];
          final at = _project(frame, _v(point[0]), _v(point[1]));
          if (starts.contains(i)) path.moveTo(at.dx, at.dy);
          path.lineTo(at.dx, at.dy);
        }
        canvas.drawPath(
          path,
          overlay
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2 * radius
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
        if (cursor != null) {
          canvas.drawCircle(cursor!, radius, pen..style = PaintingStyle.stroke);
        }
      default:
        canvas.drawCircle(center, radius, shadow..style = PaintingStyle.stroke);
        canvas.drawCircle(center, radius, pen..style = PaintingStyle.stroke);
        canvas.drawCircle(
          center,
          radius * (1 - _v(m['feather'])),
          Paint()
            ..style = PaintingStyle.stroke
            ..color = Colors.white54,
        );
        pin(center);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PhotoPainter old) =>
      old.frame != frame ||
      old.image != image ||
      old.detail != detail ||
      old.peek != peek ||
      old.native != native ||
      old.before != before ||
      old.mask != mask ||
      old.split != split ||
      old.crop != crop ||
      old.cursor != cursor;
}
