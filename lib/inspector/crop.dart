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
    final changed = rect != _full || turns != 0 || flip != 0;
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
        icon: LucideIcons.flipHorizontal,
        iconOnly: true,
      ),
      _Button(
        'Flip vertical',
        () => _orient(2 - turns, 1 - flip, (p) => Offset(p.dx, 1 - p.dy)),
        icon: LucideIcons.flipVertical,
        iconOnly: true,
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Group('Orientation', LucideIcons.rotateCw, [
          Row(
            children: [
              for (final button in orient) ...[
                Expanded(child: button),
                const SizedBox(width: 5),
              ],
              SizedBox(
                width: 43,
                child: Text(
                  '${turns * 90}°',
                  textAlign: TextAlign.right,
                  style: const TextStyle(color: _muted),
                ),
              ),
            ],
          ),
        ]),
        _Group(
          'Lens & perspective',
          LucideIcons.focus,
          [
            for (final item in const [
              ('angle', 'Straighten'),
              ('distortion', 'Distortion'),
              ('vertical', 'Vertical'),
              ('horizontal', 'Horizontal'),
              ('zoom', 'Scale'),
            ])
              _Adjustment(
                item.$2,
                _number(recipe[item.$1]),
                (v, done) => change({item.$1: v}, done),
                min: item.$1 == 'angle'
                    ? -45
                    : item.$1 == 'zoom'
                    ? 0
                    : -100,
                max: item.$1 == 'angle' ? 45 : 100,
                decimals: item.$1 == 'angle' ? 2 : 0,
              ),
            const SizedBox(height: 6),
            const Text(
              'Manual correction · Auto-fills edges before crop',
              style: TextStyle(color: _muted, fontSize: 11),
            ),
          ],
          reset:
              [
                'angle',
                'distortion',
                'vertical',
                'horizontal',
                'zoom',
              ].any((k) => _number(recipe[k]) != 0)
              ? () => change({
                  'angle': 0,
                  'distortion': 0,
                  'vertical': 0,
                  'horizontal': 0,
                  'zoom': 0,
                }, true)
              : null,
        ),
        _Group('Aspect ratio', LucideIcons.ratio, [
          for (final row in [
            ['Original', '1:1', '4:5'],
            ['3:2', '4:3', '16:9'],
          ]) ...[
            Row(
              children: [
                for (final label in row) ...[
                  if (label != row.first) const SizedBox(width: 5),
                  Expanded(
                    child: _Button(
                      label,
                      () => _fit((_ratios[label] ?? aspect) / aspect),
                      selected:
                          (current - (_ratios[label] ?? aspect)).abs() < .001 &&
                          (label != 'Original' ||
                              !_ratios.containsValue(aspect)),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 5),
          ],
          _Button(
            'Swap width and height',
            () => _fit(1 / current / aspect),
            icon: LucideIcons.arrowLeftRight,
            filled: false,
          ),
        ]),
        _Group(
          'Crop bounds',
          LucideIcons.crop,
          [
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
            const SizedBox(height: 8),
            if (imageSize != null)
              Text(
                '${(rect.width * (turns.isOdd ? size.height : size.width)).round()} × ${(rect.height * (turns.isOdd ? size.width : size.height)).round()} px',
                style: const TextStyle(color: _muted),
              ),
          ],
          reset: rect == _full
              ? null
              : () => change({'crop': _edgesOf(_full)}, true),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: _Button(
            'Reset crop & orientation',
            changed
                ? () {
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
                      if (recipe['masks'] is List)
                        'masks': _transformMasks(recipe['masks'], undo),
                    }, true);
                  }
                : null,
            icon: LucideIcons.rotateCcw,
          ),
        ),
      ],
    );
  }
}
