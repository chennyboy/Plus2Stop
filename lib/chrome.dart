import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:window_manager/window_manager.dart';
import 'library/library.dart';
import 'jobs.dart';
import 'delivery.dart';
import 'theme.dart';
export 'theme.dart';

Widget action(
  IconData icon,
  String hint,
  VoidCallback? press, {
  String? label,
  bool active = false,
  bool filled = false,
  bool compact = false,
  double size = 18,
  double height = 40,
  double? width,
  Color? color,
}) {
  final fg = filled
      ? base
      : active
      ? accent
      : color ?? (label == null ? dust : ink);
  return Tooltip(
    message: shortcut(hint),
    child: SizedBox(
      height: height,
      width: width ?? (label == null ? height : null),
      child: TextButton(
        style: TextButton.styleFrom(
          foregroundColor: fg,
          overlayColor: filled ? canvasMatte : accent,
          disabledForegroundColor: dust.withValues(alpha: .5),
          backgroundColor: filled
              ? (press == null ? border : accent)
              : active
              ? selectedSurface
              : null,
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: EdgeInsets.symmetric(
            horizontal: label == null
                ? 0
                : compact
                ? 6
                : 12,
          ),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          textStyle: text.copyWith(fontWeight: FontWeight.w600),
        ),
        onPressed: press,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: size,
              semanticLabel: label == null ? hint.split('   ').first : null,
            ),
            if (label != null) ...[
              gap,
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

/// The glyph stays centered on the 60 point rail, even with text scaling.
Widget railButton(
  IconData icon,
  String hint,
  VoidCallback? press, {
  bool selected = false,
  bool primary = false,
}) {
  final filled = selected || primary;
  return Semantics(
    selected: primary ? null : selected,
    child: Tooltip(
      message: shortcut(hint),
      child: SizedBox.square(
        dimension: 44,
        child: IconButton(
          onPressed: press,
          icon: Icon(
            icon,
            size: primary ? 24 : 22,
            semanticLabel: hint.split('   ').first,
          ),
          style:
              IconButton.styleFrom(
                padding: EdgeInsets.zero,
                backgroundColor: primary
                    ? accent
                    : selected
                    ? ink
                    : null,
                foregroundColor: filled ? base : const Color(0xffe1e1e4),
                shape: primary
                    ? const CircleBorder()
                    : RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                      ),
              ).copyWith(
                side: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.focused)
                      ? BorderSide(
                          color: filled ? const Color(0xff16659c) : focusRing,
                          width: 3,
                        )
                      : null,
                ),
              ),
        ),
      ),
    ),
  );
}

class BrowseRail extends StatelessWidget {
  final bool home, empty;
  final LibraryPanel section;
  final VoidCallback goHome, add, care, help;
  final ValueChanged<LibraryPanel> browse;
  const BrowseRail({
    super.key,
    required this.home,
    required this.empty,
    required this.section,
    required this.goHome,
    required this.add,
    required this.care,
    required this.help,
    required this.browse,
  });

  @override
  Widget build(BuildContext context) {
    Widget target(IconData icon, String hint, LibraryPanel value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: railButton(
        icon,
        hint,
        () => browse(value),
        selected: !home && section == value,
      ),
    );
    return Material(
      color: toolRail,
      child: SizedBox(
        width: 60,
        child: Column(
          children: [
            const SizedBox(height: 14),
            if (!empty) ...[
              railButton(
                LucideIcons.plus,
                'Add photos   Ctrl+I',
                add,
                primary: true,
              ),
              const SizedBox(height: 14),
            ],
            railButton(LucideIcons.house, 'Home', goHome, selected: home),
            if (!empty) ...[
              const Divider(indent: 14, endIndent: 14, height: 30),
              target(LucideIcons.images, 'Library   G', LibraryPanel.photos),
              target(LucideIcons.album, 'Albums', LibraryPanel.albums),
              target(LucideIcons.tags, 'Tags', LibraryPanel.tags),
            ],
            const Spacer(),
            railButton(LucideIcons.database, 'Catalog care   F8', care),
            const SizedBox(height: 10),
            railButton(LucideIcons.circleHelp, 'Keyboard shortcuts   ?', help),
            const SizedBox(height: 14),
          ],
        ),
      ),
    );
  }
}

class WindowStrip extends StatelessWidget {
  const WindowStrip(this.title, {super.key});
  final String title;
  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xff1c1c1e),
    child: SizedBox(
      height: 32,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DragToMoveArea(
            child: Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 135),
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: small.copyWith(fontWeight: FontWeight.w500),
              ),
            ),
          ),
          if (!Platform.isMacOS)
            Align(
              alignment: Alignment.centerRight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  action(
                    LucideIcons.minus,
                    'Minimize',
                    windowManager.minimize,
                    height: 32,
                    width: 42,
                    size: 15,
                  ),
                  action(
                    LucideIcons.square,
                    'Maximize or restore',
                    () async => await windowManager.isMaximized()
                        ? windowManager.unmaximize()
                        : windowManager.maximize(),
                    height: 32,
                    width: 42,
                    size: 13,
                  ),
                  action(
                    LucideIcons.x,
                    'Close',
                    windowManager.close,
                    height: 32,
                    width: 42,
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

class TopBar extends StatelessWidget {
  final String title;
  final VoidCallback goHome, library, help, import, care, showQueue;
  final VoidCallback? export, undo, redo, before, focus, exchange;
  final bool editing, comparing, split, empty;
  final JobProgress progress;
  final ExportQueue queue;
  const TopBar({
    super.key,
    required this.title,
    required this.goHome,
    required this.library,
    required this.help,
    required this.import,
    required this.care,
    required this.showQueue,
    required this.progress,
    required this.queue,
    this.export,
    this.before,
    this.exchange,
    this.undo,
    this.redo,
    this.focus,
    this.editing = false,
    this.comparing = false,
    this.split = false,
    this.empty = false,
  });

  Widget _menu() {
    PopupMenuItem<VoidCallback> item(
      IconData icon,
      String label,
      VoidCallback call,
    ) => PopupMenuItem(
      value: call,
      child: Row(
        children: [
          Icon(icon, size: 19, color: dust),
          const SizedBox(width: 12),
          Flexible(child: Text(shortcut(label), style: text)),
        ],
      ),
    );
    return PopupMenuButton<VoidCallback>(
      tooltip: 'More actions',
      position: PopupMenuPosition.under,
      icon: const Icon(
        LucideIcons.ellipsis,
        color: ink,
        size: 22,
        semanticLabel: 'More actions',
      ),
      onSelected: (call) => call(),
      itemBuilder: (_) => [
        item(LucideIcons.house, 'Home', goHome),
        item(LucideIcons.images, 'Library   G', library),
        if (!comparing) ...[
          item(LucideIcons.imagePlus, 'Add photos   Ctrl+I', import),
          if (exchange != null)
            item(LucideIcons.fileText, 'Portable edits   Ctrl+S', exchange!),
          item(LucideIcons.database, 'Catalog care   F8', care),
        ],
        item(LucideIcons.listChecks, 'Export queue', showQueue),
        item(LucideIcons.keyboard, 'Keyboard shortcuts   ?', help),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final compact =
        MediaQuery.sizeOf(context).width < 1000 ||
        MediaQuery.textScalerOf(context).scale(15) > 20;
    final photo = editing || comparing;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!Platform.isMacOS) WindowStrip(title),
        Material(
          color: const Color(0xff232325),
          child: Container(
            height: 56,
            padding: const EdgeInsets.only(right: 12),
            decoration: const BoxDecoration(border: Border(bottom: line)),
            child: Row(
              children: [
                SizedBox(
                  width: 60,
                  child: Center(
                    child: IconButton(
                      tooltip: 'Plus2Stop Home',
                      onPressed: goHome,
                      style: IconButton.styleFrom(
                        padding: const EdgeInsets.all(3),
                      ),
                      icon: Image.asset(
                        'docs/plus2stop.png',
                        height: 38,
                        width: 38,
                        semanticLabel: 'Plus2Stop Home',
                      ),
                    ),
                  ),
                ),
                if (photo)
                  action(
                    LucideIcons.chevronLeft,
                    'Library   G',
                    library,
                    label: 'Library',
                    size: 20,
                    compact: true,
                  )
                else
                  Text(
                    'Plus2Stop',
                    style: text.copyWith(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                Expanded(
                  child: DragToMoveArea(
                    child: Container(color: Colors.transparent),
                  ),
                ),
                ListenableBuilder(
                  listenable: progress,
                  builder: (context, _) {
                    if (!progress.running) return const SizedBox.shrink();
                    final label =
                        '${progress.label} ${progress.total == 0 ? '…' : '${progress.finished}/${progress.total}'}';
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox.square(
                          dimension: 17,
                          child: CircularProgressIndicator(
                            semanticsLabel: label,
                            strokeWidth: 2,
                            value: progress.total == 0
                                ? null
                                : progress.finished / progress.total,
                          ),
                        ),
                        gap,
                        if (!compact)
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 180),
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: small,
                            ),
                          ),
                        action(
                          LucideIcons.x,
                          'Stop after this photo',
                          progress.cancelled ? null : progress.cancel,
                        ),
                        rule,
                      ],
                    );
                  },
                ),
                if (editing) ...[
                  action(
                    LucideIcons.undo2,
                    'Undo   Ctrl+Z',
                    undo,
                    size: 20,
                    height: 44,
                  ),
                  action(
                    LucideIcons.redo2,
                    'Redo   Ctrl+Y',
                    redo,
                    size: 20,
                    height: 44,
                  ),
                  rule,
                  action(
                    LucideIcons.eye,
                    'Before and after   B',
                    before,
                    active: split,
                    size: 21,
                    height: 44,
                  ),
                  action(
                    LucideIcons.maximize,
                    'Focus   F6',
                    focus,
                    size: 20,
                    height: 44,
                  ),
                  rule,
                ],
                if (export != null) ...[
                  if (photo)
                    OutlinedButton.icon(
                      onPressed: export,
                      icon: const Icon(LucideIcons.upload, size: 18),
                      label: const Text('Export'),
                    )
                  else
                    action(
                      LucideIcons.upload,
                      'Export   Ctrl+Shift+E',
                      export,
                      label: compact ? null : 'Export',
                    ),
                  if (!photo) rule,
                ],
                if (!photo) ...[
                  ListenableBuilder(
                    listenable: queue,
                    builder: (context, _) {
                      if (empty && queue.entries.isEmpty) {
                        return const SizedBox.shrink();
                      }
                      final count = queue.failed > 0
                          ? '${queue.failed} failed'
                          : queue.pending > 0
                          ? '${queue.pending} pending'
                          : '';
                      return action(
                        queue.failed > 0
                            ? LucideIcons.triangleAlert
                            : queue.paused && queue.pending > 0
                            ? LucideIcons.pause
                            : LucideIcons.listChecks,
                        count.isEmpty ? 'Export queue' : 'Export queue, $count',
                        showQueue,
                        active: count.isNotEmpty,
                        label: compact
                            ? null
                            : count.isEmpty
                            ? 'Export queue'
                            : count,
                        size: 20,
                      );
                    },
                  ),
                  rule,
                  action(
                    LucideIcons.keyboard,
                    'Keyboard shortcuts   ?',
                    help,
                    size: 21,
                    height: 44,
                  ),
                ],
                const SizedBox(width: 8),
                _menu(),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class RatingBar extends StatelessWidget {
  const RatingBar({
    super.key,
    required this.photo,
    required this.rate,
    required this.flag,
    this.compact = false,
    this.mixedRatings = false,
    this.mixedFlags = false,
  });
  final Photo photo;
  final ValueChanged<int> rate, flag;
  final bool compact, mixedRatings, mixedFlags;
  @override
  Widget build(BuildContext context) {
    final stars = mixedRatings ? 0 : photo.rating;
    final flagValue = mixedFlags ? 0 : photo.flag;
    final side = compact ? 34.0 : 40.0;
    Widget mark(int value) {
      final selected = flagValue == value;
      final hint = selected
          ? 'Remove flag   U'
          : value == 1
          ? 'Pick   P'
          : 'Reject   X';
      return Semantics(
        selected: selected,
        child: action(
          value == 1 ? LucideIcons.flag : LucideIcons.flagOff,
          hint,
          () => flag(selected ? 0 : value),
          active: selected,
          height: 40,
          width: side,
          size: compact ? 18 : 21,
        ),
      );
    }

    return SizedBox(
      width: compact ? 246 : 302,
      height: 40,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          mark(1),
          mark(-1),
          VerticalDivider(
            width: compact ? 8 : 22,
            indent: 9,
            endIndent: 9,
            color: fieldEdge,
          ),
          for (int i = 1; i <= 5; i++)
            Semantics(
              selected: stars == i,
              child: action(
                LucideIcons.star,
                stars == i
                    ? 'Clear rating   0'
                    : '$i ${i == 1 ? 'star' : 'stars'}',
                () => rate(stars == i ? 0 : i),
                height: 40,
                width: side,
                color: i <= stars ? accent : dust,
                size: compact ? 19 : 22,
                active: i == stars,
              ),
            ),
        ],
      ),
    );
  }
}

class Filmstrip extends StatefulWidget {
  final int currentIndex;
  final List<Photo> photos;
  final ValueChanged<Photo> onOpen;
  final VoidCallback? previous, next;
  const Filmstrip({
    super.key,
    required this.currentIndex,
    required this.photos,
    required this.onOpen,
    this.previous,
    this.next,
  });
  @override
  State<Filmstrip> createState() => _FilmstripState();
}

class _FilmstripState extends State<Filmstrip> {
  final _controller = ScrollController();
  double _extent = 0;
  int _index = -1;
  double _width = 0;

  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || !_controller.hasClients || _index < 0) return;
    final x = _index * _extent;
    final scroll = _controller.position;
    if (x < scroll.pixels ||
        x + _extent > scroll.pixels + scroll.viewportDimension) {
      final dest = (x + (_extent - scroll.viewportDimension) / 2).clamp(
        0.0,
        scroll.maxScrollExtent,
      );
      if (MediaQuery.disableAnimationsOf(context)) {
        _controller.jumpTo(dest);
      } else {
        _controller.animateTo(
          dest,
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
        );
      }
    }
  });

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _thumbnail(BuildContext context, int i) {
    final photo = widget.photos[i];
    final selected = i == widget.currentIndex;
    final flag = switch (photo.flag) {
      1 => 'Picked',
      -1 => 'Rejected',
      _ => 'Unflagged',
    };
    final description =
        '${photo.name}, ${i + 1} of ${widget.photos.length}, $flag, ${photo.rating} stars';
    return Semantics(
      button: true,
      selected: selected,
      label: description,
      child: Tooltip(
        message: photo.name,
        excludeFromSemantics: true,
        child: TextButton(
          onPressed: () => widget.onOpen(photo),
          style:
              TextButton.styleFrom(
                minimumSize: Size.zero,
                padding: const EdgeInsets.all(4),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ).copyWith(
                side: WidgetStateProperty.resolveWith(
                  (states) => BorderSide(
                    color: states.contains(WidgetState.focused)
                        ? focusRing
                        : selected
                        ? accent
                        : Colors.transparent,
                    width: 2,
                  ),
                ),
              ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.file(
                  File(photo.thumbnail),
                  fit: BoxFit.cover,
                  cacheWidth: 244,
                  gaplessPlayback: true,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) =>
                      const Icon(LucideIcons.imageOff, color: dust),
                ),
                if (selected)
                  const Positioned(
                    top: 4,
                    right: 4,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: accent,
                        shape: BoxShape.circle,
                      ),
                      child: Padding(
                        padding: EdgeInsets.all(2),
                        child: Icon(LucideIcons.check, color: base, size: 12),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Material(
    color: panel,
    child: SizedBox(
      height: MediaQuery.sizeOf(context).height < 700 ? 78 : 98,
      child: LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth - 92;
          final count = widget.photos.length;
          if (count == 0 || width < 64) return const SizedBox.shrink();
          final extent = (width / count).clamp(92.0, 127.0);
          final index = widget.currentIndex;
          if (_extent != extent || _index != index || _width != width) {
            _extent = extent;
            _index = index;
            _width = width;
            _reveal();
          }
          return Row(
            children: [
              action(
                LucideIcons.chevronLeft,
                'Previous photo',
                widget.previous ??
                    (index > 0
                        ? () => widget.onOpen(widget.photos[index - 1])
                        : null),
                width: 46,
                height: 44,
                size: 21,
              ),
              Expanded(
                child: Center(
                  child: SizedBox(
                    width: extent * count,
                    child: Listener(
                      onPointerSignal: (event) {
                        if (event is PointerScrollEvent &&
                            _controller.hasClients &&
                            event.scrollDelta.dy != 0) {
                          _controller.position.pointerScroll(
                            event.scrollDelta.dy,
                          );
                        }
                      },
                      child: ListView.builder(
                        controller: _controller,
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        scrollDirection: Axis.horizontal,
                        itemExtent: extent,
                        itemCount: count,
                        itemBuilder: _thumbnail,
                      ),
                    ),
                  ),
                ),
              ),
              action(
                LucideIcons.chevronRight,
                'Next photo',
                widget.next ??
                    (index >= 0 && index < count - 1
                        ? () => widget.onOpen(widget.photos[index + 1])
                        : null),
                width: 46,
                height: 44,
                size: 21,
              ),
            ],
          );
        },
      ),
    ),
  );
}
