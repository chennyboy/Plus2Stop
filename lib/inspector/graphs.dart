part of 'inspector.dart';

const _rgb = [Color(0xffff686b), Color(0xff67db97), Color(0xff649dff)];

class _Histogram extends StatefulWidget {
  const _Histogram(this.bins);
  final List<List<int>> bins;

  @override
  State<_Histogram> createState() => _HistogramState();
}

class _HistogramState extends State<_Histogram> {
  int _visible = 7;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(child: Text('Histogram', style: _heading)),
              for (int i = 0; i < 3; i++)
                Tooltip(
                  message: '${['Red', 'Green', 'Blue'][i]} channel',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(5),
                    onTap: () => setState(() {
                      _visible ^= 1 << i;
                      if (_visible == 0) _visible = 7;
                    }),
                    child: SizedBox(
                      width: 22,
                      height: 32,
                      child: Center(
                        child: Text(
                          'RGB'[i],
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 11,
                            color: _visible & (1 << i) != 0
                                ? _rgb[i]
                                : _muted.withValues(alpha: .45),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          RepaintBoundary(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: CustomPaint(
                size: const Size(double.infinity, 94),
                painter: _Distribution(widget.bins, _visible),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

void _grid(Canvas canvas, Size size) {
  canvas.drawRect(Offset.zero & size, Paint()..color = _well);
  final grid = Paint()
    ..color = const Color(0xff292c31)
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
          ..color = _rgb[i].withValues(alpha: .75)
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
              _rgb[i].withValues(alpha: .75),
              _rgb[i].withValues(alpha: .42),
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
      Row(
        children: [
          for (final c in _curveChannels.entries)
            Expanded(
              child: _Button(
                c.value,
                () => setState(() => channel = c.key),
                selected: c.key == channel,
                filled: false,
              ),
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
  int _index = 0;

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
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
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
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 8),
        const Text(
          'Click to add a point · Right-click to remove',
          style: TextStyle(color: _muted, fontSize: 11),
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
  const _CurvePainter(this.points, this.color);
  final Color color;
  final List<Offset> points;

  @override
  void paint(Canvas canvas, Size size) {
    _grid(canvas, size);
    final bounds = (Offset.zero & size).deflate(6);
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
      old.points != points || old.color != color;
}
