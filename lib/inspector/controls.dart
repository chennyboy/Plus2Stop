part of 'inspector.dart';

class _Adjustment extends StatefulWidget {
  const _Adjustment(
    this.label,
    this.value,
    this.change, {
    this.min = -100,
    this.max = 100,
    this.neutral = 0,
    this.decimals = 0,
    this.colors,
    this.percent = false,
  });
  final String label;
  final double value, min, max, neutral;
  final int decimals;
  final List<Color>? colors;
  final bool percent;
  final void Function(double value, bool done) change;

  @override
  State<_Adjustment> createState() => _AdjustmentState();
}

class _AdjustmentState extends State<_Adjustment> {
  final _focus = FocusNode();
  final _field = TextEditingController();
  bool _hover = false;
  double? _drag;
  bool _cancel = false;

  double get _value => widget.value.clamp(widget.min, widget.max);
  double get _step => math.pow(10, -widget.decimals).toDouble();
  String get _display {
    final number = _value.toStringAsFixed(widget.decimals);
    return '${widget.min < 0 && _value > 0 ? '+' : ''}$number${widget.percent ? '%' : ''}';
  }

  @override
  void initState() {
    super.initState();
    _focus.addListener(_edit);
    _field.text = _display;
  }

  @override
  void didUpdateWidget(_Adjustment oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focus.hasFocus && _field.text != _display) {
      _field.text = _display;
    } else if (_focus.hasFocus && oldWidget.value != widget.value) {
      _field.text = _value.toStringAsFixed(widget.decimals);
    }
  }

  void _edit() {
    if (_focus.hasFocus) {
      _field.text = _value.toStringAsFixed(widget.decimals);
      _field.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _field.text.length,
      );
    } else {
      final value = double.tryParse(_field.text);
      if (!_cancel &&
          value != null &&
          value.isFinite &&
          value != double.parse(_value.toStringAsFixed(widget.decimals))) {
        _set(value, true);
      }
      _cancel = false;
      _field.text = _display;
    }
    setState(() {});
  }

  @override
  void dispose() {
    _focus.dispose();
    _field.dispose();
    super.dispose();
  }

  void _set(double value, bool done) {
    value = value.clamp(widget.min, widget.max);
    value = double.parse(
      value.toStringAsFixed(widget.decimals),
    ).clamp(widget.min, widget.max);
    if (done) {
      _drag = null;
    } else {
      if (_drag == value) return;
      _drag = value;
    }
    widget.change(value, done);
  }

  void _reset() => _set(widget.neutral, true);

  void _nudge(int direction) {
    final delta =
        _step * direction * (HardwareKeyboard.instance.isShiftPressed ? 10 : 1);
    final value =
        ((_focus.hasFocus ? double.tryParse(_field.text) : null) ?? _value) +
        delta;
    if (value.isFinite) {
      _set(value, true);
      if (_focus.hasFocus) {
        _field.text = value
            .clamp(widget.min, widget.max)
            .toStringAsFixed(widget.decimals);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = _hover || _focus.hasFocus || _drag != null;
    final edited = _value != widget.neutral;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: SizedBox(
        height: 30,
        child: Row(
          children: [
            SizedBox(
              width: 77,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onDoubleTap: _reset,
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: active ? _text : const Color(0xffcdd0d5),
                  ),
                ),
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, size) {
                  final range = widget.max - widget.min;
                  void move(Offset point, bool done) {
                    final fraction = (point.dx - 6) / (size.maxWidth - 12);
                    _set(widget.min + fraction * range, done);
                  }

                  void finish() {
                    if (_drag != null) _set(_drag!, true);
                  }

                  return Semantics(
                    label: widget.label,
                    value: _display,
                    increasedValue: (_value + _step)
                        .clamp(widget.min, widget.max)
                        .toStringAsFixed(widget.decimals),
                    decreasedValue: (_value - _step)
                        .clamp(widget.min, widget.max)
                        .toStringAsFixed(widget.decimals),
                    onIncrease: () => _nudge(1),
                    onDecrease: () => _nudge(-1),
                    child: MouseRegion(
                      cursor: SystemMouseCursors.resizeLeftRight,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onDoubleTap: _reset,
                        onTapUp: (d) => move(d.localPosition, true),
                        dragStartBehavior: DragStartBehavior.down,
                        onHorizontalDragStart: (d) =>
                            move(d.localPosition, false),
                        onHorizontalDragUpdate: (d) =>
                            move(d.localPosition, false),
                        onHorizontalDragEnd: (_) => finish(),
                        onHorizontalDragCancel: finish,
                        child: CustomPaint(
                          size: Size.infinite,
                          painter: _Track(
                            (_value - widget.min) / range,
                            (widget.neutral - widget.min) / range,
                            widget.colors,
                            active,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: 6),
            SizedBox(
              width: 48,
              height: 22,
              child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.escape): () {
                    _cancel = true;
                    _focus.unfocus();
                  },
                  for (final shift in [false, true]) ...{
                    SingleActivator(
                      LogicalKeyboardKey.arrowUp,
                      shift: shift,
                    ): () =>
                        _nudge(1),
                    SingleActivator(
                      LogicalKeyboardKey.arrowDown,
                      shift: shift,
                    ): () =>
                        _nudge(-1),
                  },
                },
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: active ? _well : Colors.transparent,
                    border: Border.all(
                      color: _focus.hasFocus ? _accent : Colors.transparent,
                    ),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: TextField(
                    controller: _field,
                    focusNode: _focus,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                    textAlign: TextAlign.right,
                    textAlignVertical: TextAlignVertical.center,
                    cursorColor: _accent,
                    cursorWidth: 1,
                    mouseCursor: SystemMouseCursors.text,
                    style: TextStyle(
                      fontFamily: 'Segoe UI',
                      fontSize: 12,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: _focus.hasFocus
                          ? _text
                          : edited
                          ? _accent
                          : _muted,
                    ),
                    decoration: const InputDecoration.collapsed(hintText: null)
                        .copyWith(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 3,
                          ),
                        ),
                    onTapOutside: (_) => _focus.unfocus(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Track extends CustomPainter {
  const _Track(this.value, this.neutral, this.colors, this.active);
  final double value, neutral;
  final List<Color>? colors;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final rect = Rect.fromLTRB(6, y - 1.5, size.width - 6, y + 1.5);
    final paint = Paint()
      ..shader = LinearGradient(
        colors: colors ?? const [Color(0xff44484f), Color(0xff747980)],
      ).createShader(rect);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(2)),
      paint,
    );
    final start = rect.left + rect.width * neutral;
    final thumb = Offset(rect.left + rect.width * value, y);
    if (neutral > 0 && neutral < 1) {
      canvas.drawLine(
        Offset(start, y - 4),
        Offset(start, y + 4),
        Paint()..color = _muted,
      );
    }
    if (colors == null && value != neutral) {
      canvas.drawLine(
        Offset(start, y),
        thumb,
        Paint()
          ..color = _accent
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
    }
    final radius = active ? 5.0 : 4.5;
    canvas.drawCircle(thumb, radius + 1.4, Paint()..color = _well);
    canvas.drawCircle(thumb, radius, Paint()..color = active ? _accent : _text);
  }

  @override
  bool shouldRepaint(_Track old) =>
      old.value != value ||
      old.active != active ||
      old.colors != colors ||
      old.neutral != neutral;
}
