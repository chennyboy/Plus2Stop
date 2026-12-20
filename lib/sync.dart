import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dialogs.dart' show StudioDialog;
import 'theme.dart';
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
  final names = groups.keys.toList();
  return showDialog<Transfer>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final keys = {for (final name in chosen) ...groups[name]!};
        Widget option(String name) {
          final selected = chosen.contains(name);
          final enabled = replace || active.contains(name);
          return FilterChip(
            selected: selected,
            showCheckmark: false,
            avatar: Icon(
              selected ? LucideIcons.squareCheck : LucideIcons.square,
              size: 18,
              color: selected ? ink : dust,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            selectedColor: raised,
            backgroundColor: panel,
            side: BorderSide(color: selected ? fieldEdge : border),
            label: SizedBox(
              width: double.infinity,
              child: Text(
                name,
                style: text.copyWith(color: enabled ? ink : dust),
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
            onSelected: enabled
                ? (on) => set(() {
                    if (on) {
                      chosen.add(name);
                    } else {
                      chosen.remove(name);
                    }
                  })
                : null,
          );
        }

        return StudioDialog(
          title: 'Paste settings · $count ${count == 1 ? 'photo' : 'photos'}',
          icon: LucideIcons.clipboardPaste,
          width: 720,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Choose the adjustments to paste. Each photo keeps its orientation, crop and masks.',
                style: text,
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (ctx, box) {
                  final scale = MediaQuery.textScalerOf(ctx).scale(15) / 15;
                  final columns = (box.maxWidth / (212 * scale)).floor().clamp(
                    1,
                    3,
                  );
                  return Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final name in names)
                        SizedBox(
                          width: (box.maxWidth - 8 * (columns - 1)) / columns,
                          child: option(name),
                        ),
                    ],
                  );
                },
              ),
              const Divider(height: 24),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Reset missing values',
                  style: text.copyWith(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  replace
                      ? 'Reset any settings missing from the copied photo within each selected group.'
                      : 'Only the copied settings change. Other adjustments stay in place.',
                  style: small.copyWith(color: replace ? accent : dust),
                ),
                value: replace,
                onChanged: (v) => set(() {
                  replace = v;
                  if (!v) chosen.retainAll(active);
                }),
              ),
            ],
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
