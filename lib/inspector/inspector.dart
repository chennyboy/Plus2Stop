import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme.dart' as studio;

part 'controls.dart';
part 'edit.dart';
part 'graphs.dart';
part 'crop.dart';
part 'masks.dart';

const _panel = studio.panel;
const _line = studio.border;
const _text = studio.ink;
const _muted = studio.dust;
const _accent = studio.accent;
const _well = studio.base;
const _focusRing = studio.focusRing;
const _heading = TextStyle(
  fontSize: 15,
  color: _text,
  fontWeight: FontWeight.w500,
);
const _caption = TextStyle(fontSize: 13, color: _muted, height: 1.4);
const _digits = TextStyle(
  fontSize: 13,
  fontFeatures: [FontFeature.tabularFigures()],
);
const _inset = EdgeInsets.symmetric(horizontal: 24);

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
    this.onDone,
    this.onCancelCrop,
    this.onClose,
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
  final VoidCallback? onDone, onCancelCrop, onClose;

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
    final cropping = widget.tool == 'crop';
    final masking = widget.tool == 'mask';
    return Material(
      color: _panel,
      textStyle: const TextStyle(
        fontSize: 13,
        color: _text,
        fontWeight: FontWeight.normal,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              primary: false,
              key: PageStorageKey('inspector-${widget.tool}'),
              child: switch (widget.tool) {
                'crop' => _Crop(widget.recipe, _change, widget.imageSize),
                'mask' => _Masks(
                  widget.recipe,
                  _change,
                  widget.selectedMask,
                  widget.onSelectMask,
                  widget.onClose,
                ),
                _ => _Edit(
                  widget.recipe,
                  _change,
                  widget.onReset,
                  widget.raw,
                  widget.histogram,
                ),
              },
            ),
          ),
          if ((cropping || masking) && widget.onDone != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
              child: Row(
                children: [
                  if (cropping && widget.onCancelCrop != null) ...[
                    Expanded(child: _Button('Cancel', widget.onCancelCrop)),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: _Button(
                      'Done',
                      widget.onDone,
                      icon: LucideIcons.check,
                      primary: true,
                      tooltip: cropping ? 'Apply crop' : 'Finish masking',
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.label, this.action);
  final String label;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(15) > 21;
    final title = Semantics(
      header: true,
      child: Text(
        label,
        style: const TextStyle(
          color: _text,
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
    return Padding(
      padding: _inset,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: large
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 12),
                  title,
                  ?action,
                  const SizedBox(height: 8),
                ],
              )
            : Row(
                children: [
                  Expanded(child: title),
                  ?action,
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
    this.primary = false,
    this.tooltip,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool selected, iconOnly, filled, primary;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final button = TextButton(
      onPressed: onPressed,
      style:
          TextButton.styleFrom(
            backgroundColor: primary
                ? _accent
                : selected
                ? _text
                : filled
                ? studio.raised
                : Colors.transparent,
            foregroundColor: selected || primary
                ? studio.canvasMatte
                : filled
                ? _text
                : _muted,
            disabledForegroundColor: _muted.withValues(alpha: .55),
            padding: EdgeInsets.symmetric(
              horizontal: iconOnly ? 0 : 4,
              vertical: 4,
            ),
            minimumSize: const Size(42, 42),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            textStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ).copyWith(
            side: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.focused)) {
                return const BorderSide(color: _focusRing, width: 2);
              }
              if (filled && !primary && !selected) {
                return BorderSide(color: Theme.of(context).colorScheme.outline);
              }
              return BorderSide.none;
            }),
          ),
      child: iconOnly
          ? Icon(icon, size: 19)
          : Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 7,
              children: [
                if (icon != null) Icon(icon, size: 18),
                Text(label, textAlign: TextAlign.center),
              ],
            ),
    );
    final control = Semantics(
      selected: selected ? true : null,
      child: iconOnly ? SizedBox.square(dimension: 42, child: button) : button,
    );
    if (!iconOnly && tooltip == null) return control;
    return Tooltip(message: tooltip ?? label, child: control);
  }
}

class _Group extends StatefulWidget {
  const _Group(
    this.title,
    this.children, {
    this.reset,
    this.expanded = true,
    this.changed = 0,
  });
  final String title;
  final List<Widget> children;
  final VoidCallback? reset;
  final bool expanded;
  final int changed;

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
    return Padding(
      padding: _inset,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: _line)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    button: true,
                    expanded: _open,
                    hint: widget.changed == 0
                        ? null
                        : '${widget.changed} changed',
                    child: InkWell(
                      onTap: _toggle,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 52),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              Icon(
                                _open
                                    ? LucideIcons.chevronDown
                                    : LucideIcons.chevronRight,
                                size: 17,
                                color: _muted,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(widget.title, style: _heading),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (widget.reset != null)
                  _Button(
                    'Reset ${widget.title}',
                    widget.reset,
                    icon: LucideIcons.rotateCcw,
                    iconOnly: true,
                    filled: false,
                  ),
              ],
            ),
            if (_open) ...[...widget.children, const SizedBox(height: 8)],
          ],
        ),
      ),
    );
  }
}
