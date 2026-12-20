part of 'inspector.dart';

const _rgb = [Color(0xffff686b), Color(0xff67db97), Color(0xff649dff)];

class _Histogram extends StatefulWidget {
  const _Histogram(this.bins, this.onReset);
  final VoidCallback onReset;
  final List<List<int>> bins;

  @override
  State<_Histogram> createState() => _HistogramState();
}

class _HistogramState extends State<_Histogram> {
  int _visible = 7;

  int? _level;
  bool? _expanded;
  bool _focused = false;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _expanded =
        PageStorage.maybeOf(
              context,
            )?.readState(context, identifier: 'Histogram')
            as bool?;
  }

  void _show(bool expanded) {
    setState(() => _expanded = expanded);
    PageStorage.maybeOf(
      context,
    )?.writeState(context, expanded, identifier: 'Histogram');
  }

  Widget _channel(int i) {
    final enabled = _visible & (1 << i) != 0;
    final color = _rgb[i];
    return Tooltip(
      message: '${['Red', 'Green', 'Blue'][i]} channel',
      child: Semantics(
        button: true,
        toggled: enabled,
        child: InkWell(
          borderRadius: BorderRadius.circular(4),
          onTap: () => setState(() {
            _visible ^= 1 << i;
            if (_visible == 0) _visible = 7;
          }),
          child: SizedBox(
            width: 42,
            height: 42,
            child: Center(
              child: Text(
                'RGB'[i],
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                  color: enabled ? color : _muted,
                  decoration: enabled ? null : TextDecoration.lineThrough,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ready =
        widget.bins.length >= 3 &&
        widget.bins.take(3).every((b) => b.length == 256);
    final level = ready ? _level : null;
    final show = _expanded ?? MediaQuery.sizeOf(context).height >= 760;
    final revealControls = _hovered || _focused || _visible != 7;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (show)
          Focus(
            canRequestFocus: false,
            onFocusChange: (value) => setState(() => _focused = value),
            child: MouseRegion(
              onEnter: (_) => setState(() => _hovered = true),
              onExit: (_) => setState(() => _hovered = false),
              child: Stack(
                children: [
                  LayoutBuilder(
                    builder: (context, box) => MouseRegion(
                      cursor: ready
                          ? SystemMouseCursors.precise
                          : MouseCursor.defer,
                      onHover: ready
                          ? (event) {
                              final bin =
                                  (event.localPosition.dx / box.maxWidth * 255)
                                      .round()
                                      .clamp(0, 255);
                              if (_level != bin) setState(() => _level = bin);
                            }
                          : null,
                      onExit: (_) => setState(() => _level = null),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: SizedBox(
                          height: 122,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              RepaintBoundary(
                                child: CustomPaint(
                                  painter: _Distribution(widget.bins, _visible),
                                ),
                              ),
                              if (!ready)
                                const Center(
                                  child: Text(
                                    'Waiting for preview',
                                    style: _caption,
                                  ),
                                ),
                              if (level != null) ...[
                                Positioned(
                                  left: level / 255 * (box.maxWidth - 1),
                                  top: 0,
                                  bottom: 0,
                                  width: 1,
                                  child: const ColoredBox(
                                    color: Colors.white70,
                                  ),
                                ),
                                Positioned(
                                  left: 4,
                                  right: 4,
                                  bottom: 4,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: Colors.black87,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        child: Text.rich(
                                          TextSpan(
                                            text: 'Tone $level',
                                            children: [
                                              for (int i = 0; i < 3; i++)
                                                if (_visible & (1 << i) != 0)
                                                  TextSpan(
                                                    text:
                                                        '   ${'RGB'[i]} ${widget.bins[i][level]}',
                                                    style: TextStyle(
                                                      color: _rgb[i],
                                                    ),
                                                  ),
                                            ],
                                          ),
                                          style: _digits,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 4,
                    top: 2,
                    right: 4,
                    child: Opacity(
                      opacity: revealControls ? 1 : 0,
                      alwaysIncludeSemantics: true,
                      child: Row(
                        children: [
                          _Button(
                            'Hide histogram',
                            () => _show(false),
                            icon: LucideIcons.chevronUp,
                            iconOnly: true,
                          ),
                          const Spacer(),
                          Material(
                            color: _panel,
                            borderRadius: BorderRadius.circular(8),
                            child: Row(
                              children: [
                                for (int i = 0; i < 3; i++) _channel(i),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        _Heading(
          'Edit',
          _Button('Reset all edits', widget.onReset, filled: false),
        ),
        if (!show)
          Padding(
            padding: _inset,
            child: InkWell(
              onTap: () => _show(true),
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Row(
                  children: [
                    Icon(LucideIcons.chevronRight, size: 17, color: _muted),
                    SizedBox(width: 10),
                    Expanded(child: Text('Histogram', style: _heading)),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

void _grid(Canvas canvas, Size size) {
  canvas.drawRect(Offset.zero & size, Paint()..color = _well);
  final grid = Paint()
    ..color = studio.raised
    ..strokeWidth = 1;
  for (int i = 1; i < 4; i++) {
    final x = (size.width * i / 4).floor() + .5;
    final y = (size.height * i / 4).floor() + .5;
    canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
  }
}

class _Distribution extends CustomPainter {
  const _Distribution(this.bins, this.visible);
  final List<List<int>> bins;
  final int visible;

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height - 5;
    _grid(canvas, Size(size.width, h));
    final ramp = Rect.fromLTWH(0, h + 1, size.width, 4);
    canvas.drawRect(
      ramp,
      Paint()
        ..shader = const LinearGradient(
          colors: [Colors.black, _text],
        ).createShader(ramp),
    );
    // Ignore isolated clipping spikes when scaling. Keep a common RGB scale.
    final positive = bins.take(3).expand((b) => b).where((n) => n > 0).toList()
      ..sort();
    if (positive.isEmpty) return;
    final peak = positive[(positive.length * .99).floor()];
    for (int i = 0; i < math.min(3, bins.length); i++) {
      if (visible & (1 << i) == 0) continue;
      final channel = bins[i];
      if (channel.length < 2) continue;
      final path = Path();
      for (int j = 0; j < channel.length; j++) {
        final x = j * size.width / (channel.length - 1);
        final y = h * (1 - .92 * math.sqrt((channel[j] / peak).clamp(0, 1.2)));
        if (j == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = _rgb[i].withValues(alpha: .91)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
      path
        ..lineTo(size.width, h)
        ..lineTo(0, h)
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..blendMode = BlendMode.screen
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              _rgb[i].withValues(alpha: .3),
              _rgb[i].withValues(alpha: .16),
            ],
          ).createShader(Offset.zero & size),
      );
    }
  }

  @override
  bool shouldRepaint(_Distribution old) =>
      old.bins != bins || old.visible != visible;
}

const _identity = [
  [0.0, 0.0],
  [1.0, 1.0],
];

List<Offset> _readCurve(dynamic raw) {
  final points = <Offset>[];
  if (raw is List) {
    for (final p in raw) {
      if (p is List && p.length >= 2) {
        final x = _number(p[0]).clamp(0.0, 1.0);
        if (points.isEmpty || x > points.last.dx) {
          points.add(Offset(x, _number(p[1]).clamp(0.0, 1.0)));
        }
      }
    }
  }
  if (points.isEmpty || points.first.dx > 0) points.insert(0, Offset.zero);
  if (points.last.dx < 1) points.add(const Offset(1, 1));
  return points;
}

const _curveChannels = {
  'curve': 'Luma',
  'red': 'Red',
  'green': 'Green',
  'blue': 'Blue',
};

class _ChannelEditor extends StatefulWidget {
  const _ChannelEditor(this.recipe, this.change);
  final _Recipe recipe;
  final _Change change;
  @override
  State<_ChannelEditor> createState() => _ChannelEditorState();
}

class _ChannelEditorState extends State<_ChannelEditor> {
  String channel = 'curve';
  @override
  Widget build(BuildContext context) => Column(
    children: [
      _Curve(
        _readCurve(widget.recipe[channel]),
        (patch, done) => widget.change({channel: patch['curve']}, done),
        channel,
        key: ValueKey(channel),
      ),
      const SizedBox(height: 8),
      Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final c in _curveChannels.entries)
            _Button(
              c.value,
              () => setState(() => channel = c.key),
              selected: c.key == channel,
              filled: false,
            ),
          _Button(
            'Reset channel',
            () => widget.change({channel: _identity}, true),
            icon: LucideIcons.rotateCcw,
            iconOnly: true,
            filled: false,
          ),
        ],
      ),
    ],
  );
}

class _Curve extends StatefulWidget {
  const _Curve(this.points, this.change, this.channel, {super.key});
  final String channel;
  final List<Offset> points;
  final _Change change;
  @override
  State<_Curve> createState() => _CurveState();
}

class _CurveState extends State<_Curve> {
  List<Offset>? _drag;
  Offset? _cursor;
  int _index = 0;
  bool _focused = false;

  static const _instructions =
      'Arrows move the point. Page Up or Page Down selects a point. '
      'Return adds a point. Delete removes it.';

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || _drag != null) return KeyEventResult.ignored;
    final keys = HardwareKeyboard.instance;
    if (keys.isAltPressed || keys.isControlPressed || keys.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final points = [...widget.points];
    final last = points.length - 1;
    _index = _index.clamp(0, last);
    final point = points[_index];
    final step = (keys.isShiftPressed ? 10 : 1) / 255;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.pageUp ||
        key == LogicalKeyboardKey.pageDown) {
      final delta = key == LogicalKeyboardKey.pageUp ? -1 : 1;
      setState(() => _index = (_index + delta).clamp(0, last));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter) {
      final next = math.min(_index + 1, last);
      final a = points[next - 1];
      final b = points[next];
      if (b.dx - a.dx < .002) return KeyEventResult.handled;
      points.insert(next, Offset.lerp(a, b, .5)!);
      _index = next;
    } else if (key == LogicalKeyboardKey.delete ||
        key == LogicalKeyboardKey.backspace) {
      if (_index == 0 || _index == last) return KeyEventResult.handled;
      points.removeAt(_index);
    } else if (key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown) {
      final dy = key == LogicalKeyboardKey.arrowUp ? step : -step;
      points[_index] = Offset(point.dx, (point.dy + dy).clamp(0, 1));
    } else if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight) {
      if (_index == 0 || _index == last) return KeyEventResult.handled;
      final dx = key == LogicalKeyboardKey.arrowRight ? step : -step;
      points[_index] = Offset(
        (point.dx + dx).clamp(
          math.min(point.dx, points[_index - 1].dx + .001),
          math.max(point.dx, points[_index + 1].dx - .001),
        ),
        point.dy,
      );
    } else {
      return KeyEventResult.ignored;
    }
    _send(points, true);
    return KeyEventResult.handled;
  }

  void _send(List<Offset> points, bool done) {
    widget.change({
      'curve': List.unmodifiable([
        for (final p in points) List.unmodifiable([p.dx, p.dy]),
      ]),
    }, done);
  }

  void _finish() {
    if (_drag != null) _send(_drag!, true);
    _drag = null;
    _cursor = null;
  }

  @override
  void didUpdateWidget(_Curve oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_drag == null) _index = math.min(_index, widget.points.length - 1);
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.points[_index.clamp(0, widget.points.length - 1)];
    final cursor = _focused ? selected : _cursor;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          label: '${_curveChannels[widget.channel]} curve',
          value:
              'Point ${_index + 1} of ${widget.points.length}. Input ${(selected.dx * 255).round()}, output ${(selected.dy * 255).round()}.',
          hint: _instructions,
          child: Focus(
            debugLabel: 'Tone curve',
            onKeyEvent: _key,
            onFocusChange: (focused) => setState(() => _focused = focused),
            child: DecoratedBox(
              key: const ValueKey('Tone curve graph'),
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                border: _focused
                    ? Border.all(color: _focusRing, width: 2)
                    : null,
                borderRadius: BorderRadius.circular(4),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = Size(constraints.maxWidth, 172);
                  final bounds = (Offset.zero & size).deflate(6);
                  int nearest(Offset pos) => widget.points.indexWhere(
                    (point) => (bounds.pivot(point) - pos).distance <= 10,
                  );

                  void move(Offset pos) {
                    final points = _drag!;
                    final x = (pos.dx - bounds.left) / bounds.width;
                    final y = 1 - (pos.dy - bounds.top) / bounds.height;
                    final edge = _index == 0 || _index == points.length - 1;
                    points[_index] = Offset(
                      edge
                          ? points[_index].dx
                          : x.clamp(
                              math.min(
                                points[_index].dx,
                                points[_index - 1].dx + .001,
                              ),
                              math.max(
                                points[_index].dx,
                                points[_index + 1].dx - .001,
                              ),
                            ),
                      y.clamp(0.0, 1.0),
                    );
                    _cursor = points[_index];
                    _send(points, false);
                  }

                  void start(Offset pos) {
                    _drag = [...widget.points];
                    _index = nearest(pos);
                    if (_index < 0) {
                      final x = ((pos.dx - bounds.left) / bounds.width).clamp(
                        0.0,
                        1.0,
                      );
                      _index = _drag!.indexWhere((p) => p.dx >= x);
                      if (_index > 0 && x - _drag![_index - 1].dx < .015) {
                        _index--;
                      } else if (_drag![_index].dx - x >= .015) {
                        _drag!.insert(_index, Offset(x, 0));
                      }
                    }
                    move(pos);
                  }

                  return MouseRegion(
                    cursor: SystemMouseCursors.precise,
                    onHover: (event) {
                      final p = event.localPosition - bounds.topLeft;
                      setState(
                        () => _cursor = Offset(
                          (p.dx / bounds.width).clamp(0.0, 1.0),
                          (1 - p.dy / bounds.height).clamp(0.0, 1.0),
                        ),
                      );
                    },
                    onExit: (_) => setState(() => _cursor = null),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      dragStartBehavior: DragStartBehavior.down,
                      onPanStart: (d) => start(d.localPosition),
                      onPanUpdate: (d) => move(d.localPosition),
                      onPanEnd: (_) => _finish(),
                      onPanCancel: _finish,
                      onTapUp: (d) {
                        start(d.localPosition);
                        _finish();
                      },
                      onSecondaryTapUp: (d) {
                        final i = nearest(d.localPosition);
                        if (i > 0 && i < widget.points.length - 1) {
                          _send([...widget.points]..removeAt(i), true);
                        }
                      },
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: CustomPaint(
                          size: size,
                          painter: _CurvePainter(
                            widget.points,
                            widget.channel == 'curve'
                                ? _accent
                                : _rgb[_curveChannels.keys.toList().indexOf(
                                        widget.channel,
                                      ) -
                                      1],
                            cursor,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (_focused) const Text(_instructions, style: _caption),
        cursor == null
            ? const Text(
                'Click to add a point. Right-click to remove it.',
                style: _caption,
              )
            : Text(
                'Input  ${(cursor.dx * 255).round()}     Output  ${(cursor.dy * 255).round()}',
                style: _digits.copyWith(color: _text),
              ),
      ],
    );
  }
}

extension on Rect {
  Offset pivot(Offset point) =>
      Offset(left + width * point.dx, bottom - height * point.dy);
}

class _CurvePainter extends CustomPainter {
  const _CurvePainter(this.points, this.color, this.cursor);
  final Color color;
  final List<Offset> points;
  final Offset? cursor;

  @override
  void paint(Canvas canvas, Size size) {
    _grid(canvas, size);
    final bounds = (Offset.zero & size).deflate(6);
    if (cursor != null) {
      final target = bounds.pivot(cursor!);
      final guide = Paint()..color = Colors.white24;
      canvas.drawLine(
        Offset(target.dx, bounds.top),
        Offset(target.dx, bounds.bottom),
        guide,
      );
      canvas.drawLine(
        Offset(bounds.left, target.dy),
        Offset(bounds.right, target.dy),
        guide,
      );
    }
    canvas.drawLine(
      bounds.bottomLeft,
      bounds.topRight,
      Paint()..color = _muted.withValues(alpha: .4),
    );
    // The worker uses harmonic tangents for its shape-preserving spline.
    double secant(int i) =>
        (points[i + 1].dy - points[i].dy) / (points[i + 1].dx - points[i].dx);
    double slope(int i) {
      if (i == 0) return secant(0);
      if (i == points.length - 1) return secant(i - 1);
      final a = secant(i - 1), b = secant(i);
      return a * b <= 0 ? 0 : 2 * a * b / (a + b);
    }

    final first = bounds.pivot(points.first);
    final path = Path()..moveTo(first.dx, first.dy);
    for (var i = 1; i < points.length; i++) {
      final h = (points[i].dx - points[i - 1].dx) / 3;
      final a = bounds.pivot(points[i - 1] + Offset(h, h * slope(i - 1)));
      final b = bounds.pivot(points[i] - Offset(h, h * slope(i)));
      final c = bounds.pivot(points[i]);
      path.cubicTo(a.dx, a.dy, b.dx, b.dy, c.dx, c.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = 1.5
        ..style = PaintingStyle.stroke,
    );
    for (final point in points) {
      canvas.drawCircle(bounds.pivot(point), 4.5, Paint()..color = _text);
      canvas.drawCircle(bounds.pivot(point), 3, Paint()..color = _well);
    }
  }

  @override
  bool shouldRepaint(_CurvePainter old) =>
      old.points != points || old.color != color || old.cursor != cursor;
}
