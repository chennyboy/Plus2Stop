part of 'inspector.dart';

const _maskTypes = {
  'radial': ('Radial', LucideIcons.circleDashed),
  'linear': ('Linear', LucideIcons.squareSplitVertical),
  'brush': ('Brush', LucideIcons.brush),
};

_Recipe _geometry(String type) => {
  'type': type,
  'x': .5,
  'y': type == 'linear' ? .75 : .5,
  'x2': .5,
  'y2': .25,
  'radius': type == 'brush' ? .06 : .3,
};

List<dynamic> _transformMasks(List masks, Offset Function(Offset) transform) {
  _Recipe rotate(Map mask) {
    final defaults = _geometry(mask['type'] ?? 'radial');
    Offset rotatePair(String x, String y) => transform(
      Offset(_number(mask[x], defaults[x]), _number(mask[y], defaults[y])),
    );
    final start = rotatePair('x', 'y');
    final end = rotatePair('x2', 'y2');
    List<double> rotatePoint(List point) {
      final p = transform(Offset(_number(point[0]), _number(point[1])));
      return List.unmodifiable([p.dx, p.dy]);
    }

    return Map<String, dynamic>.unmodifiable({
      ...mask,
      'x': start.dx,
      'y': start.dy,
      'x2': end.dx,
      'y2': end.dy,
      if (mask['points'] is List)
        'points': List.unmodifiable([
          for (final p in mask['points'])
            p is List && p.length >= 2 ? rotatePoint(p) : p,
        ]),
    });
  }

  return List.unmodifiable([for (final m in masks) m is Map ? rotate(m) : m]);
}

class _Masks extends StatelessWidget {
  const _Masks(
    this.recipe,
    this.change,
    this.selected,
    this.select,
    this.onClose,
  );
  final VoidCallback? onClose;
  final _Recipe recipe;
  final _Change change;
  final int selected;
  final ValueChanged<int> select;

  @override
  Widget build(BuildContext context) {
    final masks = recipe['masks'] is List ? recipe['masks'] as List : const [];
    final hasSelection = selected >= 0 && selected < masks.length;
    final mask = hasSelection
        ? Map<String, dynamic>.from(masks[selected])
        : <String, dynamic>{};
    final type = mask['type'] ?? 'radial';
    final defaults = _geometry(type);
    final invert = mask['invert'] == true;

    void write(List next, bool done) =>
        change({'masks': List.unmodifiable(next)}, done);
    void add(String type) {
      final next = Map<String, dynamic>.unmodifiable({
        ..._geometry(type),
        'points': const [],
        'invert': false,
        'feather': .5,
        for (final key in _local.keys) key: 0,
      });
      write([...masks, next], true);
      select(masks.length);
    }

    void remove(int i) {
      write([...masks]..removeAt(i), true);
      select(
        math.min(selected > i ? selected - 1 : selected, masks.length - 2),
      );
    }

    void update(_Recipe patch, bool done) {
      final next = [...masks];
      next[selected] = Map<String, dynamic>.unmodifiable({...mask, ...patch});
      write(next, done);
    }

    _Adjustment adjust(
      String key,
      String label, {
      double min = 0,
      String? fieldLabel,
    }) {
      final double fallback = key == 'feather' ? .5 : defaults[key];
      return _Adjustment(
        label,
        _number(mask[key], fallback) * 100,
        (value, done) => update({key: value / 100}, done),
        min: min,
        fieldLabel: fieldLabel,
        neutral: fallback * 100,
        percent: true,
        decimals: 1,
      );
    }

    Widget position(String label, String x, String y) {
      final xEntry = adjust(x, '$label X', fieldLabel: 'X');
      final yEntry = adjust(y, '$label Y', fieldLabel: 'Y');
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: LayoutBuilder(
          builder: (context, box) {
            final scale = MediaQuery.textScalerOf(context).scale(15);
            if (box.maxWidth < scale * 18) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: _caption),
                  const SizedBox(height: 6),
                  xEntry,
                  const SizedBox(height: 6),
                  yEntry,
                ],
              );
            }
            return Row(
              children: [
                SizedBox(width: 58, child: Text(label, style: _caption)),
                Expanded(child: xEntry),
                const SizedBox(width: 12),
                Expanded(child: yEntry),
              ],
            );
          },
        ),
      );
    }

    final large = MediaQuery.textScalerOf(context).scale(15) > 20;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Heading(
          'Masks',
          onClose == null
              ? null
              : _Button(
                  'Close masks',
                  onClose,
                  icon: LucideIcons.x,
                  iconOnly: true,
                  filled: false,
                ),
        ),
        Padding(
          padding: _inset,
          child: LayoutBuilder(
            builder: (context, size) {
              return Wrap(
                children: [
                  for (final entry in _maskTypes.entries)
                    SizedBox(
                      width: large ? size.maxWidth : size.maxWidth / 3,
                      child: Tooltip(
                        message: 'Add ${entry.key} mask',
                        child: TextButton(
                          onPressed: () => add(entry.key),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 2,
                              vertical: 12,
                            ),
                            foregroundColor: _text,
                          ),
                          child: Flex(
                            mainAxisSize: MainAxisSize.min,
                            direction: large ? Axis.horizontal : Axis.vertical,
                            children: [
                              Icon(entry.value.$2, size: 22),
                              const SizedBox(width: 10, height: 8),
                              Text(
                                entry.value.$1,
                                style: const TextStyle(fontSize: 15),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Divider(height: 12, color: _line),
              const SizedBox(height: 12),
              if (masks.isEmpty)
                const Text(
                  'Use Radial for a subject, Linear for a gradual change or Brush to paint an area.',
                  style: _caption,
                ),
              for (int i = 0; i < masks.length; i++)
                Material(
                  color: i == selected ? studio.raised : Colors.transparent,
                  borderRadius: BorderRadius.circular(7),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          button: true,
                          selected: i == selected,
                          child: InkWell(
                            onTap: () => select(i),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 13,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    _maskTypes[masks[i]['type']]?.$2 ??
                                        LucideIcons.circleDashed,
                                    color: i == selected ? _text : _muted,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      '${_maskTypes[masks[i]['type']]?.$1 ?? 'Mask'} ${i + 1}',
                                      style: TextStyle(
                                        fontSize: 16,
                                        color: i == selected ? _text : _muted,
                                        fontWeight: i == selected
                                            ? FontWeight.w500
                                            : FontWeight.normal,
                                      ),
                                    ),
                                  ),
                                  if (i == selected)
                                    const Icon(
                                      LucideIcons.check,
                                      color: _accent,
                                      size: 18,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (i == selected)
                        PopupMenuButton<String>(
                          tooltip: 'Change mask type',
                          initialValue: type,
                          color: _panel,
                          icon: const Icon(
                            LucideIcons.chevronDown,
                            size: 18,
                            color: _muted,
                          ),
                          onSelected: (t) {
                            if (t != type) update(_geometry(t), true);
                          },
                          itemBuilder: (_) => [
                            for (final entry in _maskTypes.entries)
                              PopupMenuItem(
                                value: entry.key,
                                child: Row(
                                  children: [
                                    Icon(
                                      entry.value.$2,
                                      size: 18,
                                      color: _muted,
                                    ),
                                    const SizedBox(width: 10),
                                    Text(entry.value.$1),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      _Button(
                        'Delete mask ${i + 1}',
                        () => remove(i),
                        icon: LucideIcons.trash2,
                        iconOnly: true,
                        filled: false,
                      ),
                    ],
                  ),
                ),
              if (hasSelection) ...[
                const SizedBox(height: 18),
                Text(switch (type) {
                  'brush' =>
                    'Drag on the photo to paint. Lift and drag again to add a stroke.',
                  'linear' =>
                    'Drag either pin to move the gradient, or enter its start and end points.',
                  _ =>
                    'Drag the center to move the mask or its edge to resize it.',
                }, style: _caption),
                const SizedBox(height: 16),
                if (type != 'brush')
                  position(type == 'linear' ? 'Start' : 'Center', 'x', 'y'),
                if (type == 'linear')
                  position('End', 'x2', 'y2')
                else ...[
                  adjust('radius', 'Radius', min: .1),
                  adjust('feather', 'Feather'),
                ],
                if (type == 'brush' &&
                    mask['points'] is List &&
                    mask['points'].isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _Button(
                    'Clear strokes',
                    () =>
                        update({'points': const [], 'breaks': const []}, true),
                    icon: LucideIcons.rotateCcw,
                  ),
                ],
                CheckboxListTile(
                  value: invert,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text(
                    'Invert',
                    style: TextStyle(fontSize: 15, color: _text),
                  ),
                  onChanged: (value) =>
                      update({'invert': value ?? false}, true),
                ),
              ],
            ],
          ),
        ),
        if (hasSelection)
          _adjustments('Local adjustments', _local, mask, update),
      ],
    );
  }
}
