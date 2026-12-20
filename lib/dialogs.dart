import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;
import 'chrome.dart';
import 'delivery.dart';

Future<String?> nameDialog(
  BuildContext context,
  String title,
  Set<String> used,
) async {
  String value = '';
  return showDialog(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, set) {
        final duplicate = used.any(
          (name) => name.toLowerCase() == value.toLowerCase(),
        );
        final ok = value.isNotEmpty && !duplicate;
        return AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 310,
            child: TextField(
              autofocus: true,
              maxLength: 60,
              decoration: InputDecoration(
                hintText: 'Name',
                errorText: duplicate ? 'That name already exists' : null,
              ),
              onChanged: (s) => set(() => value = s.trim()),
              onSubmitted: (_) {
                if (ok) Navigator.pop(context, value);
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: ok ? () => Navigator.pop(context, value) : null,
              child: const Text('Save'),
            ),
          ],
        );
      },
    ),
  );
}

Future<void> shortcuts(BuildContext context) => showDialog(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('Keyboard shortcuts'),
    content: SizedBox(
      width: 400,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final pair in const {
              'Import files or folder': 'Ctrl + I',
              'Catalog backup and original checks': 'F8',
              'Export selection': 'Ctrl + Shift + E',
              'Compare two photos': 'Q',
              'Undo rating or flag in Library': 'Ctrl + Z',
              'Paste selected settings': 'Ctrl + Shift + V',
              'Portable edits (current photo)': 'Ctrl + S',
              'Sample neutral gray / output clipping': 'W / J',
              'Auto-advance after rating or flag': 'A',
              'Library  /  Develop': 'G  /  D',
              'Previous  /  Next': '←  /  →',
              'Rate  /  Clear rating': '1 – 5  /  0',
              'Pick  /  Reject  /  Clear': 'P  /  X  /  U',
              'Edit  /  Crop  /  Mask': 'E  /  C  /  M',
              'Compare with original': 'B',
              'Looks  /  History': 'L  /  H',
              'Fit  /  Actual pixels': 'F  /  Z or double-click',
              'Show original': r'Hold \',
              'Pan while masking': 'Middle-drag',
              'Toggle chrome': 'Tab',
              'Undo  /  Redo': 'Ctrl + Z  /  Ctrl + Y',
              'Copy  /  Paste look': 'Ctrl + C  /  Ctrl + V',
              'Keyboard shortcuts': '?',
            }.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  children: [
                    Expanded(child: Text(pair.key, style: text)),
                    Text(pair.value, style: small.copyWith(color: gold)),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
    actions: [
      FilledButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Done'),
      ),
    ],
  ),
);

Future<bool?> pickImport(BuildContext context) => showDialog(
  context: context,
  builder: (context) => SimpleDialog(
    title: const Text('Add to library'),
    children: [
      const Padding(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 12),
        child: SizedBox(
          width: 385,
          child: Text(
            'Files stay in place. We record a fingerprint to verify moved originals. Drop files here or choose a source.',
            style: small,
          ),
        ),
      ),
      for (final dir in [false, true])
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 24),
          leading: Icon(
            dir ? LucideIcons.folder : LucideIcons.images,
            color: gold,
          ),
          title: Text(dir ? 'Import a folder' : 'Choose photos', style: text),
          subtitle: Text(
            dir
                ? 'Includes all subfolders'
                : 'Camera RAW, JPEG, PNG, WebP or TIFF',
            style: small,
          ),
          onTap: () => Navigator.pop(context, dir),
        ),
    ],
  ),
);

class ExportDialog extends StatefulWidget {
  final String source;
  final int count;
  final ExportSpec? previous;
  const ExportDialog({
    super.key,
    required this.source,
    required this.count,
    this.previous,
  });
  @override
  State<ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<ExportDialog> {
  late String folder = widget.previous?.folder ?? p.dirname(widget.source);
  late String ext = widget.previous?.extension ?? 'jpg';
  late int size = widget.previous?.size ?? 0;
  late String profile = widget.previous?.profile ?? 'srgb';
  late int quality = widget.previous?.quality ?? 94;
  late String suffix = widget.previous?.suffix ?? '-developed';
  late bool number = widget.previous?.number ?? false,
      skip = widget.previous?.skip ?? false;
  ExportSpec get spec => ExportSpec(
    folder,
    extension: ext,
    profile: profile,
    size: size,
    quality: quality,
    suffix: suffix,
    number: number,
    skip: skip,
  );
  static const labels = {'jpg': 'JPEG', 'png': 'PNG', 'tif': '16-bit TIFF'};
  @override
  Widget build(BuildContext context) {
    final count = '${widget.count} photo${widget.count == 1 ? '' : 's'}';
    return AlertDialog(
      title: Text('Export $count'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Destination', style: small),
              const SizedBox(height: 6),
              OutlinedButton.icon(
                onPressed: () async {
                  final dir = await FilePicker.platform.getDirectoryPath(
                    initialDirectory: folder,
                  );
                  if (mounted && dir != null) setState(() => folder = dir);
                },
                icon: const Icon(LucideIcons.folderOpen, size: 16),
                label: Text(
                  folder,
                  style: text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(height: 18),
              const Text('File format', style: small),
              const SizedBox(height: 6),
              SegmentedButton<String>(
                segments: [
                  for (final pair in labels.entries)
                    ButtonSegment(value: pair.key, label: Text(pair.value)),
                ],
                selected: {ext},
                onSelectionChanged: (s) => setState(() => ext = s.first),
                showSelectedIcon: false,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Expanded(child: Text('ICC profile', style: small)),
                  for (final entry in const {
                    'srgb': 'sRGB',
                    'p3': 'Display P3',
                  }.entries)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: ChoiceChip(
                        showCheckmark: false,
                        label: Text(entry.value, style: text),
                        selected: profile == entry.key,
                        onSelected: (_) => setState(() => profile = entry.key),
                      ),
                    ),
                ],
              ),
              if (ext == 'jpg')
                Row(
                  children: [
                    const Text('Quality', style: small),
                    Expanded(
                      child: Slider(
                        min: 1,
                        max: 100,
                        value: quality.toDouble(),
                        onChanged: (q) => setState(() => quality = q.round()),
                      ),
                    ),
                    Text('$quality%', style: text),
                  ],
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      initialValue: size == 0 ? '' : '$size',
                      style: text,
                      decoration: const InputDecoration(
                        labelText: 'Long edge · px',
                        hintText: 'Full resolution',
                        floatingLabelBehavior: FloatingLabelBehavior.always,
                      ),
                      onChanged: (s) => setState(
                        () => size = s.isEmpty ? 0 : int.tryParse(s) ?? -1,
                      ),
                    ),
                  ),
                  gap,
                  Expanded(
                    child: TextFormField(
                      initialValue: suffix,
                      style: text,
                      decoration: const InputDecoration(
                        labelText: 'Filename suffix',
                      ),
                      onChanged: (s) => setState(() => suffix = s),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Checkbox(
                    value: number,
                    onChanged: (v) => setState(() => number = v!),
                  ),
                  const Text('Number files', style: text),
                  const Spacer(),
                  Checkbox(
                    value: skip,
                    onChanged: (v) => setState(() => skip = v!),
                  ),
                  const Text('Skip existing', style: text),
                ],
              ),
              const SizedBox(height: 10),
              if (!spec.valid)
                const Text(
                  'Use 0–65535 px and a valid filename suffix (60 characters max).',
                  style: TextStyle(color: Colors.orangeAccent),
                ),
              Text(
                '${spec.stem(widget.source, 1)}.$ext',
                style: text,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 6),
              Text(
                '${profile == 'srgb' ? 'sRGB for sharing' : 'Display P3 • Preview stays sRGB'} • No upscaling\nCamera metadata is omitted. Existing files are never replaced.',
                style: small,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: spec.valid ? () => Navigator.pop(context, spec) : null,
          child: const Text('Add to queue'),
        ),
      ],
    );
  }
}
