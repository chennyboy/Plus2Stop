import 'dart:io';
import 'dart:math' as math;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;
import 'theme.dart';
import 'delivery.dart';
import 'library/catalog.dart';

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
        return StudioDialog(
          title: title,
          icon: LucideIcons.bookmark,
          width: 450,
          body: TextField(
            autofocus: true,
            maxLength: 60,
            style: text,
            decoration: InputDecoration(
              labelText: 'Name',
              errorText: duplicate ? 'That name already exists' : null,
            ),
            onChanged: (s) => set(() => value = s.trim()),
            onSubmitted: (_) {
              if (ok) Navigator.pop(context, value);
            },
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

Future<void> shortcuts(BuildContext context) {
  const groups = {
    'Navigation': {
      'Next / previous control': 'Tab / Shift+Tab',
      'Activate button': 'Space',
      'Close dialog': 'Esc',
    },
    'Files': {
      'Import photos or folders': 'Ctrl+I',
      'Export selection': 'Ctrl+Shift+E',
      'Portable edits': 'Ctrl+S',
      'Catalog care': 'F8',
    },
    'Library': {
      'Library / Develop': 'G / D',
      'Search photos': 'Ctrl+F',
      'Select all': 'Ctrl+A',
      'Previous / next photo': '← / →',
      'Rate / clear rating': '1–5 / 0',
      'Pick / reject / unflag': 'P / X / U',
      'Auto-advance': 'A',
      'Undo rating or flag': 'Ctrl+Z',
    },
    'Compare photos': {
      'Open or close comparison': 'Q',
      'Activate focused side': 'Space',
      'Swap photos': 'S',
      'Link zoom and pan': 'L',
    },
    'Develop': {
      'Edit / crop / mask': 'E / C / M',
      'Looks / history': 'L / H',
      'Sample neutral gray': 'W',
      'Show clipping': 'J',
      'Split before and after': 'B',
      'Show original': r'Hold \',
      'Fit / actual pixels': 'F / Z',
      'Pan while masking': 'Middle-drag',
      'Hide or show panels': 'F6',
    },
    'Edits': {
      'Undo': 'Ctrl+Z',
      'Redo': 'Ctrl+Y',
      'Copy look': 'Ctrl+C',
      'Paste look': 'Ctrl+V',
      'Paste selected settings': 'Ctrl+Shift+V',
      'Keyboard shortcuts': '?',
    },
  };
  final scale = MediaQuery.textScalerOf(context).scale(15) / 15;
  final stack = MediaQuery.sizeOf(context).width < 820 || scale > 1.2;
  Widget group(String title) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        title,
        style: text.copyWith(fontSize: 15, fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 8),
      for (final entry in groups[title]!.entries)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              Expanded(child: Text(entry.key, style: text)),
              gap,
              DecoratedBox(
                decoration: BoxDecoration(
                  color: raised,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: border),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  child: Text(
                    shortcut(entry.value),
                    style: small.copyWith(color: ink),
                  ),
                ),
              ),
            ],
          ),
        ),
      const SizedBox(height: 12),
    ],
  );
  return showDialog(
    context: context,
    builder: (ctx) => StudioDialog(
      title: 'Keyboard shortcuts',
      icon: LucideIcons.keyboard,
      width: 858,
      body: stack
          ? Column(children: groups.keys.map(group).toList())
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    children: [
                      group('Navigation'),
                      group('Library'),
                      group('Edits'),
                    ],
                  ),
                ),
                const SizedBox(width: 40),
                Expanded(
                  child: Column(
                    children: [
                      group('Files'),
                      group('Develop'),
                      group('Compare photos'),
                    ],
                  ),
                ),
              ],
            ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Done'),
        ),
      ],
    ),
  );
}

/// A shared desktop sheet. The heading and actions remain reachable while
/// the content scrolls, including at the smallest supported window size.
class StudioDialog extends StatelessWidget {
  const StudioDialog({
    super.key,
    required this.title,
    required this.width,
    required this.body,
    this.icon,
    this.actions = const [],
    this.scrollBody = true,
    this.onClose,
    this.canClose = true,
  });

  final String title;
  final double width;
  final Widget body;
  final IconData? icon;
  final List<Widget> actions;
  final bool scrollBody, canClose;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).height < 750;
    final pad = compact ? 20.0 : 28.0;
    return Dialog(
      backgroundColor: const Color(0xff252527),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xff4d4d51)),
      ),
      insetPadding: EdgeInsets.all(compact ? 18 : 32),
      child: SizedBox(
        width: width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                pad,
                compact ? 8 : 15,
                pad - 10,
                compact ? 8 : 15,
              ),
              child: Row(
                children: [
                  if (icon != null) ...[
                    Icon(icon, color: dust, size: 22),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Semantics(
                      header: true,
                      namesRoute: true,
                      child: Text(
                        title,
                        style: text.copyWith(
                          fontSize: 19,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  gap,
                  IconButton(
                    tooltip: 'Close',
                    onPressed: canClose
                        ? onClose ?? () => Navigator.pop(context)
                        : null,
                    icon: const Icon(LucideIcons.x, size: 21),
                  ),
                ],
              ),
            ),
            if (actions.isNotEmpty) const Divider(height: 1),
            Flexible(
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: pad,
                  vertical: actions.isEmpty
                      ? 0
                      : compact
                      ? 12
                      : 20,
                ),
                child: scrollBody ? SingleChildScrollView(child: body) : body,
              ),
            ),
            if (actions.isNotEmpty) ...[
              const Divider(height: 1),
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: pad,
                  vertical: compact ? 8 : 16,
                ),
                child: Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 4,
                  children: actions,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

Future<bool?> pickImport(BuildContext context) => showDialog(
  context: context,
  builder: (ctx) => StudioDialog(
    title: 'Add to library',
    width: 572,
    body: Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Your originals stay in place. Edits are saved separately.',
            style: text.copyWith(fontSize: 14, color: dust),
          ),
          const SizedBox(height: 25),
          for (final folder in [false, true]) ...[
            if (folder) const SizedBox(height: 14),
            OutlinedButton(
              autofocus: !folder,
              onPressed: () => Navigator.pop(ctx, folder),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 80),
                backgroundColor: raised,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    folder ? LucideIcons.folderOpen : LucideIcons.images,
                    size: 24,
                    color: ink,
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          folder ? 'Import a folder' : 'Choose photos',
                          style: text.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          folder
                              ? 'Include photos in all subfolders'
                              : 'Camera RAW, JPEG, PNG, WebP and TIFF',
                          style: text.copyWith(color: dust),
                        ),
                      ],
                    ),
                  ),
                  gap,
                  const Icon(LucideIcons.chevronRight, size: 20, color: dust),
                ],
              ),
            ),
          ],
          const SizedBox(height: 28),
          Text(
            'You can also drop files directly onto Home.',
            style: text.copyWith(color: dust),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  ),
);

/// Only load the local thumbnail. A missing cache file must never make the
/// UI decode a full-resolution original just to show the export settings.
class ExportThumbnail extends StatelessWidget {
  const ExportThumbnail(this.photo, {super.key, this.fit = BoxFit.contain});

  final Photo? photo;
  final BoxFit fit;
  @override
  Widget build(BuildContext context) {
    const placeholder = Center(
      child: Icon(LucideIcons.image, size: 26, color: dust),
    );
    final path = photo?.thumbnail;
    return ClipRRect(
      borderRadius: BorderRadius.circular(5),
      child: ColoredBox(
        color: base,
        child: path == null || path.isEmpty
            ? placeholder
            : Image.file(
                File(path),
                fit: fit,
                frameBuilder: (_, child, frame, _) =>
                    frame == null ? placeholder : child,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => placeholder,
              ),
      ),
    );
  }
}

class ExportDialog extends StatefulWidget {
  final String source;
  final Photo? photo;
  final int count;
  final ExportSpec? previous;
  const ExportDialog({
    super.key,
    required this.source,
    required this.count,
    this.previous,
    this.photo,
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

  Future<void> _destination() async {
    final dir = await FilePicker.platform.getDirectoryPath(
      initialDirectory: folder,
    );
    if (mounted && dir != null) setState(() => folder = dir);
  }

  // Match source.rs: rotate, round each crop boundary, then shrink the long edge.
  String get _dimensions {
    final item = widget.photo;
    final fw = item?.metadata['width'], fh = item?.metadata['height'];
    if (item == null || fw is! int || fh is! int || fw <= 0 || fh <= 0) {
      return size > 0 ? '$size px long edge' : 'Full size';
    }
    final turned = (item.recipe['turns'] as num? ?? 0).toInt().isOdd;
    final crop = item.recipe['crop'];
    int span(int length, int offset) {
      if (crop is! List || crop.length != 4) return length;
      int pos(int i) => ((crop[i] as num).clamp(0, 1) * length).round();
      final start = math.min(length - 1, pos(offset));
      return math.max(1, pos(offset + 2) - start);
    }

    final w = span(turned ? fh : fw, 0), h = span(turned ? fw : fh, 1);
    final scale = size <= 0 ? 1.0 : math.min(1.0, size / math.max(w, h));
    int fit(int axis) => math.max(1, (axis * scale).round());
    return '${fit(w)} × ${fit(h)} px';
  }

  Widget _field(String label, Widget control) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(label, style: text.copyWith(fontWeight: FontWeight.w500)),
      const SizedBox(height: 8),
      control,
    ],
  );

  Widget _options<T>(
    String label,
    Map<T, String> labels,
    T value,
    ValueChanged<T> change,
  ) => Semantics(
    label: label,
    child: DropdownButtonHideUnderline(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: base,
          border: Border.all(color: Theme.of(context).colorScheme.outline),
          borderRadius: BorderRadius.circular(7),
        ),
        child: DropdownButton<T>(
          padding: const EdgeInsetsDirectional.only(start: 13, end: 12),
          value: value,
          icon: const Icon(LucideIcons.chevronDown, size: 17, color: dust),
          style: text,
          focusColor: Theme.of(context).focusColor,
          borderRadius: BorderRadius.circular(8),
          dropdownColor: panel,
          itemHeight: null,
          isExpanded: true,
          items: [
            for (final e in labels.entries)
              DropdownMenuItem<T>(value: e.key, child: Text(e.value)),
          ],
          onChanged: (v) {
            if (v != null) setState(() => change(v));
          },
        ),
      ),
    ),
  );

  Widget _pair(bool stacked, Widget first, Widget second) => stacked
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [first, const SizedBox(height: 16), second],
        )
      : Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: first),
            const SizedBox(width: 16),
            Expanded(child: second),
          ],
        );

  Widget _preview(String file, String format, String space, bool stacked) {
    final preview = AspectRatio(
      aspectRatio: 1.5,
      child: ExportThumbnail(widget.photo),
    );
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.count > 1) ...[
          const Text('First output', style: small),
          const SizedBox(height: 4),
        ],
        Tooltip(
          message: file,
          child: Text(
            file,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: text.copyWith(fontSize: 15, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          '$_dimensions   ·   $format   ·   $space',
          style: text.copyWith(color: dust),
        ),
      ],
    );
    final note = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(LucideIcons.info, size: 18, color: dust),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            'Exports a new file without camera metadata. Your original stays in place.\nNo upscaling.${profile == "p3" ? " Preview stays sRGB." : ""}',
            style: text.copyWith(color: dust, height: 1.45),
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (stacked)
          Row(
            children: [
              SizedBox(width: 120, child: preview),
              const SizedBox(width: 16),
              Expanded(child: info),
            ],
          )
        else ...[
          preview,
          const SizedBox(height: 22),
          info,
        ],
        const Divider(height: 36),
        note,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = '${widget.count} photo${widget.count == 1 ? '' : 's'}';
    final file = '${spec.stem(widget.source, 1)}.$ext';
    const profiles = {'srgb': 'sRGB', 'p3': 'Display P3'};
    final formats = {
      'jpg': 'JPEG',
      'png': 'PNG',
      ext == 'tiff' ? 'tiff' : 'tif': '16-bit TIFF',
    };
    final error = !p.isAbsolute(folder)
        ? 'Choose an export folder.'
        : size < 0 || size > 65535
        ? 'Enter a long edge from 1 to 65,535 px or leave it blank for full size.'
        : !spec.valid
        ? 'Use a suffix of up to 60 characters without reserved characters or path separators.'
        : null;
    final scale = MediaQuery.textScalerOf(context).scale(15) / 15;
    return StudioDialog(
      title: widget.count == 1 ? 'Export photo' : 'Export photos',
      width: 920,
      body: LayoutBuilder(
        builder: (context, box) {
          final stacked = box.maxWidth < 760 * scale;
          final single = box.maxWidth < 450 * scale;
          final preview = _preview(
            file,
            formats[ext]!,
            profiles[profile]!,
            stacked,
          );
          final controls = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _field(
                'Destination',
                Row(
                  children: [
                    Expanded(
                      child: Tooltip(
                        message: folder,
                        child: OutlinedButton(
                          onPressed: _destination,
                          style: OutlinedButton.styleFrom(
                            backgroundColor: base,
                            alignment: AlignmentDirectional.centerStart,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                LucideIcons.folderOpen,
                                size: 18,
                                color: dust,
                              ),
                              gap,
                              Expanded(
                                child: Text(
                                  folder,
                                  style: text,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton(
                      onPressed: _destination,
                      child: const Text('Choose…'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              _pair(
                single,
                _field(
                  'Format',
                  _options('Format', formats, ext, (v) => ext = v),
                ),
                _field(
                  'Color profile',
                  _options(
                    'Color profile',
                    profiles,
                    profile,
                    (v) => profile = v,
                  ),
                ),
              ),
              if (ext == 'jpg') ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Text('Quality', style: text),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Semantics(
                        label: 'JPEG quality',
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 3,
                            activeTrackColor: ink,
                            inactiveTrackColor: fieldEdge,
                            thumbColor: ink,
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 7,
                            ),
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 16,
                            ),
                          ),
                          child: Slider(
                            min: 1,
                            max: 100,
                            value: quality.toDouble(),
                            semanticFormatterCallback: (v) => '${v.round()}%',
                            onChanged: (v) =>
                                setState(() => quality = v.round()),
                          ),
                        ),
                      ),
                    ),
                    Text('$quality%', style: text),
                  ],
                ),
              ],
              const Divider(height: 25),
              _pair(
                single,
                _field(
                  'Long edge (px)',
                  Semantics(
                    label: 'Long edge in pixels',
                    child: TextFormField(
                      key: const ValueKey('edge'),
                      initialValue: size == 0 ? '' : '$size',
                      style: text,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(hintText: 'Full size'),
                      onChanged: (s) => setState(() {
                        final value = int.tryParse(s.trim());
                        size = s.trim().isEmpty
                            ? 0
                            : value != null && value > 0
                            ? value
                            : -1;
                      }),
                    ),
                  ),
                ),
                _field(
                  'Filename suffix',
                  Semantics(
                    label: 'Filename suffix',
                    child: TextFormField(
                      key: const ValueKey('suffix'),
                      initialValue: suffix,
                      style: text,
                      decoration: const InputDecoration(hintText: 'None'),
                      onChanged: (s) => setState(() => suffix = s),
                    ),
                  ),
                ),
              ),
              if (error != null)
                Semantics(
                  liveRegion: true,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      error,
                      style: small.copyWith(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              CheckboxListTile(
                title: const Text('Number files', style: text),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: number,
                onChanged: (v) => setState(() => number = v!),
              ),
              const SizedBox(height: 8),
              _pair(
                single,
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: EdgeInsets.only(top: single ? 0 : 12),
                    child: const Text('If the filename exists', style: text),
                  ),
                ),
                _options(
                  'If the filename exists',
                  const {false: 'Add a number', true: 'Skip existing'},
                  skip,
                  (v) => skip = v,
                ),
              ),
            ],
          );
          return stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [preview, const SizedBox(height: 20), controls],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 34, child: preview),
                    const SizedBox(width: 40),
                    Expanded(flex: 49, child: controls),
                  ],
                );
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          icon: const Icon(LucideIcons.upload, size: 18),
          onPressed: spec.valid ? () => Navigator.pop(context, spec) : null,
          label: Text('Export $count'),
        ),
      ],
    );
  }
}
