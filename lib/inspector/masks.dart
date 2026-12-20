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
  const _Masks(this.recipe, this.change, this.selected, this.select);
  final _Recipe recipe;
  final _Change change;
  final int selected;
  final ValueChanged<int> select;

  Widget _types(ValueChanged<String> choose) => Row(
    children: [
      for (final entry in _maskTypes.entries) ...[
        if (entry.key != 'radial') const SizedBox(width: 5),
        Expanded(
          child: _Button(
            entry.value.$1,
            () => choose(entry.key),
            icon: entry.value.$2,
            tooltip: 'Add ${entry.key} mask',
          ),
        ),
      ],
    ],
  );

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

    _Adjustment adjust(String key, String label, {double min = 0}) {
      final double fallback = key == 'feather' ? .5 : defaults[key];
      return _Adjustment(
        label,
        _number(mask[key], fallback) * 100,
        (value, done) => update({key: value / 100}, done),
        min: min,
        neutral: fallback * 100,
        percent: true,
        decimals: 1,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Group('Add mask', LucideIcons.plus, [
          _types(add),
          const SizedBox(height: 12),
          if (masks.isEmpty)
            const Text(
              'Choose a shape or brush, then position it on the photo.',
              style: TextStyle(color: _muted, height: 1.5),
            ),
          for (int i = 0; i < masks.length; i++)
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(5),
                    onTap: () => select(i),
                    child: Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 9),
                      decoration: BoxDecoration(
                        color: i == selected ? _line : null,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _maskTypes[masks[i]['type']]?.$2 ??
                                LucideIcons.circleDashed,
                            color: i == selected ? _accent : _muted,
                            size: 15,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '${_maskTypes[masks[i]['type']]?.$1 ?? 'Mask'} ${i + 1}',
                              style: TextStyle(
                                color: i == selected ? _text : _muted,
                              ),
                            ),
                          ),
                          if (i == selected)
                            const Icon(
                              LucideIcons.check,
                              color: _accent,
                              size: 14,
                            ),
                        ],
                      ),
                    ),
                  ),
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
        ]),
        if (hasSelection) ...[
          _Group('Shape', LucideIcons.scan, [
            Row(
              children: [
                Expanded(
                  child: PopupMenuButton<String>(
                    tooltip: 'Change mask type',
                    initialValue: type,
                    color: _panel,
                    onSelected: (t) {
                      if (t != type) update(_geometry(t), true);
                    },
                    itemBuilder: (_) => [
                      for (final entry in _maskTypes.entries)
                        PopupMenuItem(
                          value: entry.key,
                          height: 34,
                          child: Row(
                            children: [
                              Icon(entry.value.$2, size: 14, color: _muted),
                              const SizedBox(width: 10),
                              Text(
                                entry.value.$1,
                                style: const TextStyle(
                                  fontFamily: 'Segoe UI',
                                  color: _text,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                    child: Container(
                      height: 32,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: _well,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Row(
                        children: [
                          Expanded(child: Text(_maskTypes[type]?.$1 ?? 'Mask')),
                          const Icon(
                            LucideIcons.chevronDown,
                            size: 14,
                            color: _muted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _Button(
                    'Invert',
                    () => update({'invert': !invert}, true),
                    icon: invert ? LucideIcons.check : LucideIcons.contrast,
                    selected: invert,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (type != 'brush') ...[
              adjust('x', type == 'linear' ? 'Start X' : 'Center X'),
              adjust('y', type == 'linear' ? 'Start Y' : 'Center Y'),
            ],
            if (type == 'linear') ...[
              adjust('x2', 'End X'),
              adjust('y2', 'End Y'),
            ] else ...[
              adjust('radius', 'Radius', min: .1),
              adjust('feather', 'Feather'),
            ],
            if (type == 'brush') ...[
              const SizedBox(height: 8),
              if (mask['points'] is List && mask['points'].isNotEmpty)
                _Button(
                  'Clear strokes',
                  () => update({'points': const [], 'breaks': const []}, true),
                )
              else
                const Text(
                  'Paint on the photo to define the mask.',
                  style: TextStyle(color: _muted),
                ),
            ],
          ]),
          _adjustments(
            'Adjustments',
            LucideIcons.slidersHorizontal,
            _local,
            mask,
            update,
          ),
        ],
      ],
    );
  }
}
