import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'jobs.dart';
import 'library/catalog.dart';
import 'theme.dart';

/// A short list of recent work, independent of the Library's current filters.
class HomeView extends StatefulWidget {
  const HomeView({
    super.key,
    required this.catalog,
    required this.jobs,
    required this.recentImports,
    required this.recentEdits,
    required this.addPhotos,
    required this.choosePhotos,
    required this.importFolder,
    required this.viewLibrary,
    required this.openPhoto,
    required this.continueEditing,
    this.firstName,
  });

  final Catalog catalog;
  final PhotoJobs jobs;
  final List<Photo> recentImports, recentEdits;
  final VoidCallback addPhotos, choosePhotos, importFolder, viewLibrary;
  final ValueChanged<Photo> openPhoto, continueEditing;
  final String? firstName;

  @override
  State<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> {
  // Retain the welcome preference when returning from a photo in this catalog.
  late bool _hidden =
      PageStorage.maybeOf(context)?.readState(context, identifier: HomeView) ==
      true;
  bool _edits = false;

  void _toggleWelcome() {
    setState(() => _hidden = !_hidden);
    PageStorage.maybeOf(
      context,
    )?.writeState(context, _hidden, identifier: HomeView);
  }

  @override
  Widget build(BuildContext context) => Material(
    color: base,
    child: LayoutBuilder(
      builder: (context, box) {
        final compact = box.maxHeight < 680 || box.maxWidth < 1080;
        final inset = compact ? 24.0 : 44.0;
        final width = box.maxWidth - 2 * inset;
        final first = widget.catalog.isEmpty;
        return SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: inset),
          child: first
              ? ConstrainedBox(
                  constraints: BoxConstraints(minHeight: box.maxHeight),
                  child: Center(child: _welcome(compact)),
                )
              : _dashboard(width, compact),
        );
      },
    ),
  );

  Widget _welcome(bool compact) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 1006),
    child: Padding(
      padding: EdgeInsets.only(top: 28, bottom: compact ? 28 : 64),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _heading('Welcome to Plus2Stop', compact ? 23 : 26),
          const SizedBox(height: 12),
          Text(
            'Add your first photos to start a library on this ${Platform.isMacOS ? 'Mac' : 'computer'}.',
            textAlign: TextAlign.center,
            style: text.copyWith(fontSize: 16, color: dust),
          ),
          SizedBox(height: compact ? 24 : 44),
          _dropZone(compact: compact, first: true),
          SizedBox(height: compact ? 24 : 36),
          Text(
            'Camera RAW, JPEG, PNG, WebP and TIFF',
            textAlign: TextAlign.center,
            style: text.copyWith(color: dust),
          ),
        ],
      ),
    ),
  );

  Widget _dashboard(double width, bool compact) {
    final name = widget.firstName?.trim() ?? '';
    final last = widget.recentEdits.firstOrNull;
    final photos = _edits ? widget.recentEdits : widget.recentImports;
    final stack =
        width < 740 || MediaQuery.textScalerOf(context).scale(16) > 21;
    final drop = _dropZone(compact: compact);
    return Padding(
      padding: EdgeInsets.only(top: compact ? 16 : 36, bottom: 36),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _heading(
                  name.isEmpty ? 'Welcome back' : 'Welcome back, $name',
                  compact ? 20 : 23,
                ),
              ),
              gap,
              Semantics(
                expanded: !_hidden,
                child: TextButton.icon(
                  onPressed: _toggleWelcome,
                  icon: Icon(
                    _hidden ? LucideIcons.chevronDown : LucideIcons.chevronUp,
                    size: 18,
                  ),
                  label: Text(
                    _hidden ? 'Show' : 'Hide',
                    semanticsLabel: _hidden
                        ? 'Show welcome area'
                        : 'Hide welcome area',
                  ),
                ),
              ),
            ],
          ),
          if (!_hidden) ...[
            SizedBox(height: compact ? 16 : 24),
            if (last == null)
              drop
            else if (stack) ...[
              drop,
              const SizedBox(height: 16),
              _resume(last, stacked: true),
            ] else
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: drop),
                    const SizedBox(width: 20),
                    SizedBox(
                      width: math.max(300, width * .30),
                      child: _resume(last),
                    ),
                  ],
                ),
              ),
          ],
          SizedBox(height: compact || _hidden ? 16 : 32),
          _recentHeader(),
          const SizedBox(height: 20),
          if (photos.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text(
                _edits
                    ? 'Photos you edit will appear here.'
                    : 'Photos you import will appear here.',
                style: text.copyWith(color: dust),
              ),
            )
          else
            _grid(width, photos, compact),
        ],
      ),
    );
  }

  Widget _recentHeader() => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 20,
    runSpacing: 12,
    children: [
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 28,
        runSpacing: 10,
        children: [
          _heading('Recent', 20),
          DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xff18181a),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: border),
            ),
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: Wrap(
                children: [
                  for (final edits in [false, true])
                    Semantics(
                      selected: _edits == edits,
                      child: TextButton(
                        onPressed: () => setState(() => _edits = edits),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(88, 40),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          backgroundColor: _edits == edits
                              ? const Color(0xff424245)
                              : Colors.transparent,
                          foregroundColor: _edits == edits ? ink : dust,
                        ),
                        child: Text(edits ? 'Edits' : 'Imports'),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
      TextButton.icon(
        onPressed: widget.viewLibrary,
        iconAlignment: IconAlignment.end,
        icon: const Icon(LucideIcons.arrowRight, size: 19),
        label: const Text('View library'),
      ),
    ],
  );

  Widget _dropZone({required bool compact, bool first = false}) => CustomPaint(
    foregroundPainter: const _DropOutline(),
    child: Container(
      constraints: BoxConstraints(
        minHeight: compact
            ? 254
            : first
            ? 360
            : 306,
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xff1a1a1c),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.imagePlus, size: compact ? 40 : 48, color: accent),
          SizedBox(height: compact ? 16 : 24),
          Text(
            'Drop photos or folders here',
            style: text.copyWith(
              fontSize: compact ? 17 : 19,
              fontWeight: FontWeight.w700,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'Your originals stay where they are.',
            style: text.copyWith(fontSize: 14, color: dust),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          ListenableBuilder(
            listenable: widget.jobs.progress,
            builder: (context, _) {
              final busy = widget.jobs.progress.running;
              return Wrap(
                alignment: WrapAlignment.center,
                spacing: 16,
                runSpacing: 12,
                children: [
                  FilledButton.icon(
                    autofocus: first,
                    onPressed: busy
                        ? null
                        : first
                        ? widget.choosePhotos
                        : widget.addPhotos,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(164, 44),
                    ),
                    icon: Icon(
                      first ? LucideIcons.images : LucideIcons.plus,
                      size: 19,
                    ),
                    label: Text(first ? 'Choose photos' : 'Add photos'),
                  ),
                  if (first)
                    OutlinedButton.icon(
                      onPressed: busy ? null : widget.importFolder,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(177, 44),
                      ),
                      icon: const Icon(LucideIcons.folderOpen, size: 18),
                      label: const Text('Import a folder'),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    ),
  );

  Widget _resume(Photo photo, {bool stacked = false}) => _photoButton(
    label: 'Continue editing ${photo.name}',
    onPressed: () => widget.continueEditing(photo),
    radius: 14,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (stacked)
          SizedBox(height: 192, child: _preview(photo))
        else
          // Ignore the source image's intrinsic height when sizing the cards.
          Expanded(child: SizedBox(height: 0, child: _preview(photo))),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 28),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Continue editing',
                      style: text.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      photo.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.copyWith(
                        color: dust,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              gap,
              Container(
                height: 42,
                width: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: fieldEdge),
                ),
                child: const Icon(LucideIcons.arrowRight, size: 22, color: ink),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _grid(double width, List<Photo> photos, bool compact) {
    const spacing = 10.0;
    final columns = math.max(1, (width / (compact ? 215 : 255)).round());
    final height = ((width + spacing) / columns - spacing) * 2 / 3;
    final rows = <Widget>[];
    for (var start = 0; start < photos.length; start += columns) {
      final count = math.min(columns, photos.length - start);
      // Stretch a nearly full final row, but avoid enlarging a lone preview.
      final fill = columns > 2 && count == columns - 1;
      rows.add(
        SizedBox(
          height: height,
          child: Row(
            spacing: spacing,
            children: [
              for (var i = start; i < start + count; i++)
                Expanded(child: _tile(photos[i], i + 1, photos.length)),
              if (!fill)
                for (var i = count; i < columns; i++) const Spacer(),
            ],
          ),
        ),
      );
    }
    return FocusTraversalGroup(
      child: Column(spacing: spacing, children: rows),
    );
  }

  Widget _tile(Photo photo, int index, int count) {
    final flag = photo.flag == 1
        ? 'picked'
        : photo.flag == -1
        ? 'rejected'
        : 'unflagged';
    return _photoButton(
      label:
          'Open ${photo.name}, $index of $count, $flag, ${photo.rating} of 5 stars',
      onPressed: () => widget.openPhoto(photo),
      child: _preview(photo),
    );
  }

  Widget _photoButton({
    required String label,
    required VoidCallback onPressed,
    required Widget child,
    double radius = 6,
  }) => Tooltip(
    message: label,
    excludeFromSemantics: true,
    child: TextButton(
      onPressed: onPressed,
      style:
          TextButton.styleFrom(
            minimumSize: Size.zero,
            padding: EdgeInsets.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius),
            ),
            backgroundColor: panel,
          ).copyWith(
            side: WidgetStateBorderSide.resolveWith((states) {
              if (states.contains(WidgetState.focused)) {
                return const BorderSide(
                  color: focusRing,
                  width: 3,
                  strokeAlign: BorderSide.strokeAlignOutside,
                );
              }
              if (states.contains(WidgetState.hovered)) {
                return const BorderSide(
                  color: ink,
                  width: 1.5,
                  strokeAlign: BorderSide.strokeAlignOutside,
                );
              }
              return BorderSide.none;
            }),
          ),
      child: Semantics(
        label: label,
        excludeSemantics: true,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: child,
        ),
      ),
    ),
  );
}

Widget _heading(String title, double size) => Semantics(
  header: true,
  child: Text(
    title,
    style: text.copyWith(fontSize: size, fontWeight: FontWeight.bold),
  ),
);

Widget _preview(Photo photo) => Image.file(
  File(photo.thumbnail),
  fit: BoxFit.cover,
  width: double.infinity,
  height: double.infinity,
  filterQuality: FilterQuality.medium,
  errorBuilder: (context, error, stack) =>
      const Center(child: Icon(LucideIcons.imageOff, color: dust, size: 25)),
);

class _DropOutline extends CustomPainter {
  const _DropOutline();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1),
          const Radius.circular(13),
        ),
      );
    final border = Paint()
      ..color = const Color(0xff707075)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final edge in path.computeMetrics()) {
      for (double x = 0; x < edge.length; x += 11) {
        canvas.drawPath(edge.extractPath(x, x + 6), border);
      }
    }
  }

  @override
  bool shouldRepaint(_DropOutline oldDelegate) => false;
}
