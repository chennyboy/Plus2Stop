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
    this.fieldLabel,
    this.unit = '',
  });
  final String label;
  final double value, min, max, neutral;
  final int decimals;
  final List<Color>? colors;
  final bool percent;
  final String unit;
  // Coordinates use paired number fields so a gradient can be positioned
  // without dragging either of its pins.
  final String? fieldLabel;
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
  String _format(double value) {
    final number = value.toStringAsFixed(widget.decimals);
    return '${widget.min < 0 && value > 0 ? '+' : ''}$number${widget.percent ? '%' : widget.unit}';
  }

  String get _display => _format(_value);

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

  Widget _numberField(bool active) {
    final numericOnly = widget.fieldLabel != null;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          _cancel = true;
          _focus.unfocus();
        },
        for (final shift in [false, true]) ...{
          SingleActivator(LogicalKeyboardKey.arrowUp, shift: shift): () =>
              _nudge(1),
          SingleActivator(LogicalKeyboardKey.arrowDown, shift: shift): () =>
              _nudge(-1),
        },
      },
      child: Tooltip(
        message: 'Type a value or use ↑ ↓. Hold Shift for larger steps.',
        excludeFromSemantics: true,
        child: Semantics(
          label: '${widget.label} value',
          hint: 'Step $_step. Range ${widget.min} to ${widget.max}.',
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: active || numericOnly ? _well : Colors.transparent,
                border: Border.all(
                  width: _focus.hasFocus ? 2 : 1,
                  color: _focus.hasFocus
                      ? _focusRing
                      : numericOnly
                      ? Theme.of(context).colorScheme.outline
                      : Colors.transparent,
                ),
                borderRadius: BorderRadius.circular(6),
              ),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _focus.requestFocus,
                excludeFromSemantics: true,
                child: Center(
                  heightFactor: 1,
                  child: TextField(
                    controller: _field,
                    focusNode: _focus,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                      signed: true,
                    ),
                    textInputAction: TextInputAction.done,
                    textAlign: TextAlign.right,
                    textAlignVertical: TextAlignVertical.center,
                    cursorColor: _text,
                    style: _digits.copyWith(
                      color: _text,
                      fontWeight: FontWeight.w500,
                    ),
                    decoration: const InputDecoration(
                      isCollapsed: true,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                    ),
                    onTapOutside: (_) => _focus.unfocus(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _track(double width, bool active) {
    final range = widget.max - widget.min;
    void move(Offset point, bool done) {
      final fraction =
          (point.dx - _Track.endInset) / (width - 2 * _Track.endInset);
      _set(widget.min + fraction * range, done);
    }

    void finish() {
      if (_drag != null) _set(_drag!, true);
    }

    return Semantics(
      label: widget.label,
      value: _display,
      hint: 'Double-click to reset. Adjust in steps of $_step.',
      slider: true,
      increasedValue: _format((_value + _step).clamp(widget.min, widget.max)),
      decreasedValue: _format((_value - _step).clamp(widget.min, widget.max)),
      onIncrease: () => _nudge(1),
      onDecrease: () => _nudge(-1),
      child: MouseRegion(
        cursor: SystemMouseCursors.resizeLeftRight,
        child: GestureDetector(
          key: ValueKey('${widget.label} slider'),
          behavior: HitTestBehavior.opaque,
          onDoubleTap: _reset,
          onTapUp: (d) => move(d.localPosition, true),
          dragStartBehavior: DragStartBehavior.down,
          onHorizontalDragStart: (d) => move(d.localPosition, false),
          onHorizontalDragUpdate: (d) => move(d.localPosition, false),
          onHorizontalDragEnd: (_) => finish(),
          onHorizontalDragCancel: finish,
          child: CustomPaint(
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
  }

  @override
  Widget build(BuildContext context) {
    final active = _hover || _focus.hasFocus || _drag != null;
    final fontSize = MediaQuery.textScalerOf(context).scale(15);
    final field = _numberField(active);
    if (widget.fieldLabel != null) {
      return Row(
        children: [
          Text(widget.fieldLabel!, style: _caption),
          const SizedBox(width: 6),
          Expanded(child: field),
        ],
      );
    }
    final label = Tooltip(
      message: 'Double-click to reset ${widget.label}',
      excludeFromSemantics: true,
      child: GestureDetector(
        onDoubleTap: _reset,
        child: ExcludeSemantics(child: Text(widget.label)),
      ),
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: LayoutBuilder(
        builder: (context, size) {
          final stacked = size.maxWidth < fontSize * 13 || fontSize > 22;
          return Stack(
            children: [
              Positioned.fill(child: _track(size.maxWidth, active)),
              Padding(
                padding: const EdgeInsets.only(bottom: 17),
                child: stacked
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [label, const SizedBox(height: 4), field],
                      )
                    : Row(
                        children: [
                          Flexible(
                            fit: FlexFit.tight,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: label,
                            ),
                          ),
                          SizedBox(width: fontSize * 5.2, child: field),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Track extends CustomPainter {
  const _Track(this.value, this.neutral, this.colors, this.active);
  static const endInset = 6.0;
  final double value, neutral;
  final List<Color>? colors;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    const inset = endInset;
    final y = size.height - 9;
    final half = colors == null ? 1.5 : 2.0;
    final rect = Rect.fromLTRB(0, y - half, size.width, y + half);
    final paint = Paint()..color = const Color(0xff77777b);
    if (colors != null) {
      paint.shader = LinearGradient(colors: colors!).createShader(rect);
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(2)),
      paint,
    );
    final start = inset + (size.width - 2 * inset) * neutral;
    final thumb = Offset(inset + (size.width - 2 * inset) * value, y);
    if (neutral > 0 && neutral < 1) {
      canvas.drawLine(
        Offset(start, y - 4),
        Offset(start, y + 4),
        Paint()
          ..color = _muted
          ..strokeWidth = 1.5,
      );
    }
    if (colors == null && value != neutral) {
      canvas.drawLine(
        Offset(start, y),
        thumb,
        Paint()
          ..color = const Color(0xffceced1)
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
    }
    final radius = active ? 8.5 : 7.5;
    canvas.drawCircle(thumb, radius + 1.5, Paint()..color = _panel);
    canvas.drawCircle(thumb, radius, Paint()..color = active ? _accent : _text);
    canvas.drawCircle(thumb, radius - 2, Paint()..color = _panel);
  }

  @override
  bool shouldRepaint(_Track old) =>
      old.value != value ||
      old.active != active ||
      old.colors != colors ||
      old.neutral != neutral;
}
