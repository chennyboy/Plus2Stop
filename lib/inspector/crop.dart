part of 'inspector.dart';

class _Crop extends StatelessWidget {
  const _Crop(this.recipe, this.change, this.imageSize);
  final _Recipe recipe;
  final _Change change;
  final Size? imageSize;

  Rect get _bounds {
    final edges = recipe['crop'];
    if (edges is List && edges.length == 4) {
      final rect = Rect.fromLTRB(
        _number(edges[0]),
        _number(edges[1]),
        _number(edges[2], 1),
        _number(edges[3], 1),
      ).intersect(_full);
      if (!rect.isEmpty) return rect;
    }
    return _full;
  }

  static const _full = Rect.fromLTRB(0, 0, 1, 1);
  static const _ratios = {
    '1:1': 1.0,
    '4:5': 4 / 5,
    '3:2': 3 / 2,
    '4:3': 4 / 3,
    '16:9': 16 / 9,
  };
  static const _edges = ['Left', 'Top', 'Right', 'Bottom'];

  List<double> _edgesOf(Rect rect) =>
      List.unmodifiable([rect.left, rect.top, rect.right, rect.bottom]);

  void _fit(double desired) {
    final rect = _bounds;
    // Preserve the larger normalized span so trying multiple ratios doesn't
    // repeatedly shrink the crop. Keep the subject centered where possible.
    final span = math.max(rect.width, rect.height);
    final width = span * math.min(1.0, desired);
    final height = span * math.min(1.0, 1 / desired);
    final fitted = Rect.fromCenter(
      center: Offset(
        rect.center.dx.clamp(width / 2, 1 - width / 2),
        rect.center.dy.clamp(height / 2, 1 - height / 2),
      ),
      width: width,
      height: height,
    );
    change({'crop': _edgesOf(fitted.intersect(_full))}, true);
  }

  // The engine mirrors before rotating. A screen-space horizontal flip after
  // t turns is therefore a pre-flip followed by -t turns, not t turns.
  void _orient(int turns, int flip, Offset Function(Offset) transform) {
    final bounds = _bounds;
    final next = Rect.fromPoints(
      transform(bounds.topLeft),
      transform(bounds.bottomRight),
    );
    final tilt = transform(
      Offset(
        .5 + _number(recipe['horizontal']) / 200,
        .5 + _number(recipe['vertical']) / 200,
      ),
    );
    change({
      if (recipe.containsKey('horizontal') ||
          recipe.containsKey('vertical')) ...{
        'horizontal': ((tilt.dx - .5) * 200).round(),
        'vertical': ((tilt.dy - .5) * 200).round(),
      },
      if (flip != _number(recipe['flip']) && recipe.containsKey('angle'))
        'angle': -_number(recipe['angle']),
      'turns': turns % 4,
      'flip': flip,
      'crop': _edgesOf(next),
      if (recipe['masks'] is List)
        'masks': _transformMasks(recipe['masks'], transform),
    }, true);
  }

  @override
  Widget build(BuildContext context) {
    final turns = _number(recipe['turns']).toInt() % 4;
    final flip = recipe['flip'] == 1 ? 1 : 0;
    final rect = _bounds;
    final size = imageSize == null || imageSize!.isEmpty
        ? const Size.square(1)
        : imageSize!;
    final aspect = turns.isOdd ? size.height / size.width : size.aspectRatio;
    final current = rect.width / rect.height * aspect;
    final edges = _edgesOf(rect);
    const parameters = {
      'angle': 'Straighten',
      'distortion': 'Distortion',
      'vertical': 'Vertical',
      'horizontal': 'Horizontal',
      'zoom': 'Scale',
    };
    final changed =
        rect != _full ||
        turns != 0 ||
        flip != 0 ||
        parameters.keys.any((key) => _number(recipe[key]) != 0);
    final orient = [
      _Button(
        'Rotate left',
        () => _orient(turns - 1, flip, (p) => Offset(p.dy, 1 - p.dx)),
        icon: LucideIcons.rotateCcw,
        iconOnly: true,
      ),
      _Button(
        'Rotate right',
        () => _orient(turns + 1, flip, (p) => Offset(1 - p.dy, p.dx)),
        icon: LucideIcons.rotateCw,
        iconOnly: true,
      ),
      _Button(
        'Flip horizontal',
        () => _orient(-turns, 1 - flip, (p) => Offset(1 - p.dx, p.dy)),
        icon: LucideIcons.flipHorizontal2,
        iconOnly: true,
      ),
      _Button(
        'Flip vertical',
        () => _orient(2 - turns, 1 - flip, (p) => Offset(p.dx, 1 - p.dy)),
        icon: LucideIcons.flipVertical2,
        iconOnly: true,
      ),
    ];
    final ratio =
        _ratios.entries
            .where((entry) => (current - entry.value).abs() < .001)
            .firstOrNull
            ?.key ??
        ((current - aspect).abs() < .001 ? 'Original' : 'Custom');

    void reset() {
      Offset undo(Offset p) {
        for (int i = 0; i < turns; i++) {
          p = Offset(p.dy, 1 - p.dx);
        }
        return flip == 0 ? p : Offset(1 - p.dx, p.dy);
      }

      change({
        'turns': 0,
        'flip': 0,
        'crop': _edgesOf(_full),
        for (final k in parameters.keys) k: 0,
        if (recipe['masks'] is List)
          'masks': _transformMasks(recipe['masks'], undo),
      }, true);
    }

    final rotate = _Adjustment(
      'Straighten',
      _number(recipe['angle']),
      (v, done) => change({'angle': v}, done),
      min: -45,
      max: 45,
      decimals: 2,
      unit: '°',
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Heading(
          'Crop & rotate',
          _Button(
            'Reset',
            changed ? reset : null,
            filled: false,
            tooltip: 'Reset crop & orientation',
          ),
        ),
        _Group('Crop', [
          const Text('Aspect ratio', style: _caption),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: PopupMenuButton<String>(
                  tooltip: 'Choose aspect ratio',
                  initialValue: ratio,
                  color: _panel,
                  onSelected: (label) =>
                      _fit((_ratios[label] ?? aspect) / aspect),
                  itemBuilder: (_) => [
                    for (final label in ['Original', ..._ratios.keys])
                      PopupMenuItem(value: label, child: Text(label)),
                  ],
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 42),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: _well,
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: studio.fieldEdge),
                    ),
                    child: Row(
                      children: [
                        const Icon(LucideIcons.ratio, size: 18, color: _muted),
                        const SizedBox(width: 10),
                        Expanded(child: Text(ratio)),
                        const Icon(
                          LucideIcons.chevronDown,
                          size: 16,
                          color: _muted,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _Button(
                'Swap width and height',
                () => _fit(1 / current / aspect),
                icon: LucideIcons.arrowLeftRight,
                iconOnly: true,
                filled: false,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: orient,
          ),
          const SizedBox(height: 12),
          rotate,
        ]),
        _Group(
          'Geometry',
          [
            for (final item in parameters.entries.skip(1))
              _Adjustment(
                item.value,
                _number(recipe[item.key]),
                (v, done) => change({item.key: v}, done),
                min: item.key == 'zoom' ? 0 : -100,
              ),
          ],
          reset: parameters.keys.skip(1).any((k) => _number(recipe[k]) != 0)
              ? () => change({
                  for (final k in parameters.keys.skip(1)) k: 0,
                }, true)
              : null,
        ),
        _Group(
          'Crop boundaries',
          [
            const Text(
              'Drag an edge to resize or drag inside to move the crop.',
              style: _caption,
            ),
            const SizedBox(height: 8),
            for (int i = 0; i < 4; i++)
              _Adjustment(
                _edges[i],
                edges[i] * 100,
                (v, done) {
                  final next = [...edges];
                  next[i] = i < 2
                      ? math.min(v / 100, math.max(0.0, edges[i + 2] - .001))
                      : math.max(v / 100, math.min(1.0, edges[i - 2] + .001));
                  change({'crop': List.unmodifiable(next)}, done);
                },
                min: 0,
                neutral: i < 2 ? 0 : 100,
                decimals: 1,
                percent: true,
              ),
          ],
          expanded: false,
          reset: rect == _full
              ? null
              : () => change({'crop': _edgesOf(_full)}, true),
        ),
        if (imageSize != null)
          Padding(
            padding: _inset,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 16),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: _line)),
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                runSpacing: 6,
                children: [
                  const Text('Cropped size', style: _caption),
                  Text(
                    '${(rect.width * (turns.isOdd ? size.height : size.width)).round()} × ${(rect.height * (turns.isOdd ? size.width : size.height)).round()} px',
                    style: _digits,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
