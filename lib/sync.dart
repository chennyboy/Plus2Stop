import 'package:flutter/material.dart';
import 'chrome.dart';
import 'edits.dart';

const groups = <String, Set<String>>{
  'Look only': {'look'},
  'Exposure': {'exposure'},
  'Light': {'contrast', 'highlights', 'shadows', 'whites', 'blacks'},
  'White balance': {'temperature', 'tint'},
  'Color & mixer': {'saturation', 'vibrance', 'hue', 'sat', 'lum'},
  'Tone curves': {'curve', 'red', 'green', 'blue'},
  'Detail': {'denoise', 'chroma', 'sharpen', 'clarity', 'rolloff'},
  'Effects': {'vignette', 'grain'},
  'Lens & perspective': optics,
};

class Transfer {
  final Set<String> keys;
  final bool replace;
  const Transfer(this.keys, {this.replace = false});
  Recipe apply(Recipe from, Recipe to) => {
    for (final e in to.entries)
      if (!replace || !keys.contains(e.key)) e.key: e.value,
    ...only(from, keys),
  };
}

Future<Transfer?> syncDialog(BuildContext context, Recipe source, int count) {
  final active = <String>{
    for (final g in groups.entries)
      if (g.value.any(source.containsKey)) g.key,
  };
  final chosen = {...active}..remove('Lens & perspective');
  var replace = false;
  return showDialog<Transfer>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final keys = {for (final name in chosen) ...groups[name]!};
        return AlertDialog(
          title: Text(
            'Paste settings · $count ${count == 1 ? 'photo' : 'photos'}',
          ),
          content: SizedBox(
            width: 470,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Choose adjustments from the copied photo. Orientation, crop and masks always stay with each destination.',
                    style: text,
                  ),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 8,
                    runSpacing: 10,
                    children: [
                      for (final name in groups.keys)
                        FilterChip(
                          selected: chosen.contains(name),
                          label: Text(name),
                          onSelected: !replace && !active.contains(name)
                              ? null
                              : (on) => set(() {
                                  if (on) {
                                    chosen.add(name);
                                  } else {
                                    chosen.remove(name);
                                  }
                                }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Reset missing values', style: text),
                    value: replace,
                    onChanged: (v) => set(() {
                      replace = v;
                      if (!v) chosen.retainAll(active);
                    }),
                  ),
                  Text(
                    replace
                        ? 'Replace entire selected groups, even when the copied photo uses defaults.'
                        : 'Merge copied values only. No other settings will be reset.',
                    style: text.copyWith(color: replace ? gold : dust),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: keys.isEmpty
                  ? null
                  : () => Navigator.pop(ctx, Transfer(keys, replace: replace)),
              child: const Text('Apply settings'),
            ),
          ],
        );
      },
    ),
  );
}
