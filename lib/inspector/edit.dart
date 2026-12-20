part of 'inspector.dart';

const _tone = {
  'exposure': 'Exposure',
  'contrast': 'Contrast',
  'highlights': 'Highlights',
  'shadows': 'Shadows',
  'whites': 'Whites',
  'blacks': 'Blacks',
};
const _color = {
  'temperature': 'Temperature',
  'tint': 'Tint',
  'vibrance': 'Vibrance',
  'saturation': 'Saturation',
};
const _details = {
  'clarity': 'Clarity',
  'sharpen': 'Sharpen',
  'denoise': 'Denoise',
  'chroma': 'Color noise',
  'grain': 'Grain',
  'vignette': 'Vignette',
};
const _local = {
  'exposure': 'Exposure',
  'temperature': 'Temperature',
  'saturation': 'Saturation',
};
const _gradients = {
  'temperature': [Color(0xff659eef), Color(0xff87898f), Color(0xffffc15e)],
  'tint': [Color(0xff73cc8a), Color(0xff87898f), Color(0xffdb76c5)],
  'vibrance': [
    Color(0xff575960),
    Color(0xff7ca0b4),
    Color(0xff83b891),
    Color(0xffddac74),
  ],
  'saturation': [
    Color(0xff565960),
    Color(0xff7966b4),
    Color(0xff589cd8),
    Color(0xff64b48a),
    Color(0xffdfbf58),
    Color(0xffed6868),
  ],
};

_Group _adjustments(
  String title,
  IconData icon,
  Map<String, String> labels,
  _Recipe recipe,
  _Change change, {
  bool expanded = true,
}) {
  final edited = labels.keys.any((k) => _number(recipe[k]) != 0);
  return _Group(
    title,
    icon,
    [
      for (final entry in labels.entries)
        _Adjustment(
          entry.value,
          _number(recipe[entry.key]),
          (v, done) => change({entry.key: v}, done),
          min: switch (entry.key) {
            'exposure' => -5,
            'sharpen' || 'denoise' || 'grain' || 'chroma' || 'rolloff' => 0,
            _ => -100,
          },
          max: entry.key == 'exposure' ? 5 : 100,
          decimals: entry.key == 'exposure' ? 2 : 0,
          colors: _gradients[entry.key],
        ),
    ],
    expanded: expanded,
    reset: edited
        ? () => change({for (final k in labels.keys) k: 0}, true)
        : null,
  );
}

class _Edit extends StatelessWidget {
  const _Edit(this.recipe, this.change, this.onReset, this.raw);
  final bool raw;
  final _Recipe recipe;
  final _Change change;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final identity = _curveChannels.keys.every(
      (c) => _readCurve(recipe[c]).every((p) => p.dx == p.dy),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _adjustments('Light', LucideIcons.sun, _tone, recipe, change),
        _adjustments('Color', LucideIcons.palette, _color, recipe, change),
        _Group(
          'Tone curve',
          LucideIcons.chartSpline,
          [_ChannelEditor(recipe, change)],
          expanded: false,
          reset: identity
              ? null
              : () => change({
                  for (final c in _curveChannels.keys) c: _identity,
                }, true),
        ),
        _Mixer(recipe, change),
        _adjustments(
          'Detail & effects',
          LucideIcons.focus,
          {..._details, if (raw) 'rolloff': 'RAW hue'},
          recipe,
          change,
          expanded: false,
        ),
        const Divider(color: _line, height: 1),
        Padding(
          padding: const EdgeInsets.all(16),
          child: _Button(
            'Reset all edits',
            onReset,
            icon: LucideIcons.rotateCcw,
          ),
        ),
      ],
    );
  }
}

const _bands = {
  'Red': Color(0xffed5c58),
  'Orange': Color(0xfff6a048),
  'Yellow': Color(0xffebd45a),
  'Green': Color(0xff72c873),
  'Aqua': Color(0xff54c9c5),
  'Blue': Color(0xff548bea),
  'Violet': Color(0xffa078e2),
  'Magenta': Color(0xffe96ba9),
};
const _channels = {'hue': 'Hue', 'sat': 'Saturation', 'lum': 'Luminance'};

class _Mixer extends StatefulWidget {
  const _Mixer(this.recipe, this.change);
  final _Recipe recipe;
  final _Change change;
  @override
  State<_Mixer> createState() => _MixerState();
}

class _MixerState extends State<_Mixer> {
  int _band = 0;

  @override
  Widget build(BuildContext context) {
    final values = <String, List<double>>{};
    for (final channel in _channels.keys) {
      final raw = widget.recipe[channel];
      values[channel] = List.generate(
        8,
        (i) => raw is List && i < raw.length ? _number(raw[i]) : 0.0,
      );
    }
    final edited = values.values.any((v) => v.any((n) => n != 0));
    final colors = _bands.values.toList();
    final base = colors[_band];
    return _Group(
      'Color mixer',
      LucideIcons.blend,
      [
        Row(
          children: [
            for (int i = 0; i < colors.length; i++)
              Expanded(
                child: Tooltip(
                  message: _bands.keys.elementAt(i),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => setState(() => _band = i),
                    child: SizedBox(
                      height: 36,
                      child: Center(
                        child: Container(
                          width: 23,
                          height: 23,
                          padding: const EdgeInsets.all(2.5),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _band == i ? _text : Colors.transparent,
                              width: 1.5,
                            ),
                          ),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: colors[i],
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        for (final entry in _channels.entries)
          _Adjustment(
            entry.value,
            values[entry.key]![_band],
            (v, done) {
              final result = [...values[entry.key]!]..[_band] = v;
              widget.change({entry.key: List.unmodifiable(result)}, done);
            },
            colors: switch (entry.key) {
              'hue' => [colors[(_band - 1) % 8], base, colors[(_band + 1) % 8]],
              'sat' => [const Color(0xff66676c), base],
              _ => [const Color(0xff36383d), base, _text],
            },
          ),
      ],
      expanded: false,
      reset: edited
          ? () => widget.change({
              for (final key in _channels.keys)
                key: List.unmodifiable(List.filled(8, 0)),
            }, true)
          : null,
    );
  }
}
