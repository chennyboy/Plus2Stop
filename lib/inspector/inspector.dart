import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

part 'controls.dart';
part 'edit.dart';
part 'graphs.dart';
part 'crop.dart';
part 'masks.dart';

const _panel = Color(0xff1c1e21);
const _line = Color(0xff303236);
const _text = Color(0xffeff0f2);
const _muted = Color(0xffa1a5ad);
const _accent = Color(0xffe6b878);
const _well = Color(0xff141619);
const _heading = TextStyle(fontSize: 13, fontWeight: FontWeight.w600);
const _inset = EdgeInsets.symmetric(horizontal: 16);

typedef _Recipe = Map<String, dynamic>;
typedef _Change = void Function(_Recipe patch, bool finalChange);

double _number(dynamic value, [double fallback = 0]) =>
    value is num && value.isFinite ? value.toDouble() : fallback;

/// A controlled editor. Feed each new recipe back, including drag previews;
/// record history only when finalChange is true. No input collections are edited.
class Inspector extends StatefulWidget {
  const Inspector({
    super.key,
    required this.recipe,
    required this.histogram,
    required this.onChange,
    required this.tool,
    required this.selectedMask,
    required this.onSelectMask,
    required this.onReset,
    this.imageSize,
    this.raw = false,
  });

  final Map<String, dynamic> recipe;
  final List<List<int>> histogram;
  final void Function(Map<String, dynamic> recipe, bool finalChange) onChange;
  final String tool;
  final int selectedMask;
  final ValueChanged<int> onSelectMask;
  final VoidCallback onReset;

  /// EXIF-oriented dimensions before recipe rotation and crop.
  final Size? imageSize;
  final bool raw;

  @override
  State<Inspector> createState() => _InspectorState();
}

class _InspectorState extends State<Inspector> {
  // Two input events can arrive before the parent has rebuilt (e.g. blurring
  // a numeric field and clicking another adjustment).
  late _Recipe _latest = widget.recipe;

  @override
  void didUpdateWidget(Inspector oldWidget) {
    super.didUpdateWidget(oldWidget);
    _latest = widget.recipe;
  }

  void _change(_Recipe patch, bool done) {
    _latest = Map<String, dynamic>.unmodifiable({..._latest, ...patch});
    widget.onChange(_latest, done);
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _panel,
      textStyle: const TextStyle(
        fontFamily: 'Segoe UI',
        fontSize: 12,
        color: _text,
      ),
      child: SingleChildScrollView(
        primary: false,
        key: PageStorageKey('inspector-${widget.tool}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Histogram(widget.histogram),
            switch (widget.tool) {
              'crop' => _Crop(widget.recipe, _change, widget.imageSize),
              'mask' => _Masks(
                widget.recipe,
                _change,
                widget.selectedMask,
                widget.onSelectMask,
              ),
              _ => _Edit(widget.recipe, _change, widget.onReset, widget.raw),
            },
          ],
        ),
      ),
    );
  }
}

class _Button extends StatelessWidget {
  const _Button(
    this.label,
    this.onPressed, {
    this.icon,
    this.selected = false,
    this.iconOnly = false,
    this.filled = true,
    this.height = 32,
    this.tooltip,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool selected, iconOnly, filled;
  final double height;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final button = SizedBox(
      height: height,
      width: iconOnly ? height : null,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          backgroundColor: selected
              ? const Color(0xff42372b)
              : filled
              ? const Color(0xff282b30)
              : Colors.transparent,
          foregroundColor: selected
              ? _accent
              : filled
              ? _text
              : _muted,
          disabledForegroundColor: _muted.withValues(alpha: .45),
          padding: EdgeInsets.zero,
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
          textStyle: const TextStyle(
            fontFamily: 'Segoe UI',
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) Icon(icon, size: 15),
            if (!iconOnly && icon != null) const SizedBox(width: 6),
            if (!iconOnly)
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ),
      ),
    );
    if (!iconOnly && tooltip == null) return button;
    return Tooltip(message: tooltip ?? label, child: button);
  }
}

class _Group extends StatefulWidget {
  const _Group(
    this.title,
    this.icon,
    this.children, {
    this.reset,
    this.expanded = true,
  });
  final String title;
  final IconData icon;
  final List<Widget> children;
  final VoidCallback? reset;
  final bool expanded;

  @override
  State<_Group> createState() => _GroupState();
}

class _GroupState extends State<_Group> {
  late bool _open;

  @override
  void initState() {
    super.initState();
    _open =
        PageStorage.maybeOf(
              context,
            )?.readState(context, identifier: widget.title)
            as bool? ??
        widget.expanded;
  }

  void _toggle() {
    setState(() => _open = !_open);
    PageStorage.maybeOf(
      context,
    )?.writeState(context, _open, identifier: widget.title);
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: _line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 43,
            child: InkWell(
              onTap: _toggle,
              child: Padding(
                padding: _inset,
                child: Row(
                  children: [
                    Icon(
                      widget.icon,
                      color: widget.reset == null ? _muted : _accent,
                      size: 16,
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(widget.title, style: _heading)),
                    if (widget.reset != null) ...[
                      _Button(
                        'Reset ${widget.title}',
                        widget.reset,
                        icon: LucideIcons.rotateCcw,
                        iconOnly: true,
                        filled: false,
                        height: 26,
                      ),
                      const SizedBox(width: 8),
                    ],
                    Icon(
                      _open
                          ? LucideIcons.chevronDown
                          : LucideIcons.chevronRight,
                      size: 14,
                      color: _muted,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_open)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: widget.children,
              ),
            ),
        ],
      ),
    );
  }
}
