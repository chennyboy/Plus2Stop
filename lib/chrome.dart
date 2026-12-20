import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:window_manager/window_manager.dart';
import 'library/library.dart';
import 'jobs.dart';
import 'delivery.dart';

const gold = Color(0xffe6b878),
    ink = Color(0xffeff0f2),
    dust = Color(0xffb4b8c0),
    panel = Color(0xff1c1e21),
    border = Color(0xff303236),
    base = Color(0xff141517);
const text = TextStyle(fontFamily: 'Segoe UI', fontSize: 13, color: ink);
const small = TextStyle(fontFamily: 'Segoe UI', fontSize: 12, color: dust);
const line = BorderSide(color: border);
const gap = SizedBox(width: 8);
const rule = VerticalDivider(
  width: 21,
  indent: 10,
  endIndent: 10,
  color: border,
);
ThemeData darkTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: gold,
    brightness: Brightness.dark,
    surface: panel,
    primary: gold,
    onPrimary: base,
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: base,
    fontFamily: 'Segoe UI',
    splashFactory: NoSplash.splashFactory,
    dividerColor: border,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
        textStyle: text.copyWith(fontWeight: FontWeight.w600),
        minimumSize: const Size(68, 34),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: line,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: base,
      isDense: true,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: line,
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: const Color(0xff26282c),
      textStyle: text,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: line,
      ),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 400),
      decoration: BoxDecoration(
        color: const Color(0xff383a40),
        borderRadius: BorderRadius.circular(5),
      ),
      textStyle: text.copyWith(fontSize: 12),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: Color(0xff36383d),
      contentTextStyle: text,
      actionTextColor: gold,
      behavior: SnackBarBehavior.floating,
    ),
  );
}

Widget action(
  IconData icon,
  String hint,
  VoidCallback? press, {
  String? label,
  bool active = false,
  bool filled = false,
  bool compact = false,
  double size = 16,
  double height = 32,
  double? width,
  Color? color,
}) {
  final fg = filled
      ? base
      : active
      ? gold
      : color ?? (label == null ? dust : ink);
  return Tooltip(
    message: hint,
    child: SizedBox(
      height: height,
      width: width ?? (label == null ? height : null),
      child: TextButton(
        style: TextButton.styleFrom(
          foregroundColor: fg,
          disabledForegroundColor: dust.withValues(alpha: .60),
          backgroundColor: filled
              ? (press == null ? border : gold)
              : active
              ? gold.withValues(alpha: .1)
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
            Icon(icon, size: size),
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

class TopBar extends StatelessWidget {
  final VoidCallback library, help, import, export, care;
  final VoidCallback? edit;
  final bool developing, hasSelection;
  final JobProgress progress;
  final ExportQueue queue;
  final VoidCallback showQueue;
  const TopBar({
    super.key,
    required this.library,
    required this.care,
    required this.help,
    required this.import,
    required this.export,
    required this.edit,
    required this.developing,
    required this.hasSelection,
    required this.progress,
    required this.queue,
    required this.showQueue,
  });
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1120;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: panel,
        border: Border(bottom: line),
      ),
      child: SizedBox(
        height: 56,
        child: Row(
          children: [
            const SizedBox(width: 18),
            const Icon(LucideIcons.aperture, color: gold, size: 24),
            gap,
            const Text(
              '+2STOP',
              semanticsLabel: 'Plus2Stop',
              style: TextStyle(
                fontFamily: 'Segoe UI',
                fontSize: 17,
                fontWeight: FontWeight.w700,
                letterSpacing: .6,
                color: ink,
              ),
            ),
            const SizedBox(width: 24),
            DecoratedBox(
              decoration: BoxDecoration(
                color: base,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: Row(
                  children: [
                    action(
                      LucideIcons.layoutGrid,
                      'Library   G',
                      library,
                      active: !developing,
                      label: 'Library',
                    ),
                    action(
                      LucideIcons.slidersHorizontal,
                      'Develop   D',
                      edit,
                      active: developing,
                      label: 'Develop',
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: DragToMoveArea(
                child: Container(color: Colors.transparent),
              ),
            ),
            action(
              LucideIcons.databaseBackup,
              'Catalog care   F8',
              care,
              label: wide ? 'Catalog' : null,
            ),
            ListenableBuilder(
              listenable: queue,
              builder: (context, _) => action(
                queue.failed > 0
                    ? LucideIcons.triangleAlert
                    : queue.paused
                    ? LucideIcons.pause
                    : LucideIcons.listOrdered,
                'Export queue',
                showQueue,
                active: queue.pending > 0 || queue.failed > 0,
                label: wide && queue.pending > 0 ? '${queue.pending}' : null,
              ),
            ),
            ListenableBuilder(
              listenable: progress,
              builder: (context, _) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (progress.running) ...[
                    SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        value: progress.total == 0
                            ? null
                            : progress.finished / progress.total,
                      ),
                    ),
                    gap,
                    Text(
                      '${progress.label} ${progress.total == 0 ? '…' : '${progress.finished}/${progress.total}'}',
                      style: small,
                    ),
                    action(
                      LucideIcons.x,
                      'Stop after this photo',
                      progress.cancelled ? null : progress.cancel,
                    ),
                  ] else ...[
                    action(
                      LucideIcons.keyboard,
                      'Keyboard shortcuts   ?',
                      help,
                    ),
                    rule,
                    action(
                      LucideIcons.import,
                      'Import photos   Ctrl+I',
                      import,
                      label: wide ? 'Import' : null,
                    ),
                    gap,
                    action(
                      LucideIcons.share,
                      'Export   Ctrl+Shift+E',
                      hasSelection ? export : null,
                      label: 'Export',
                      filled: hasSelection,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 18),
            action(
              LucideIcons.minus,
              'Minimize',
              windowManager.minimize,
              size: 15,
              width: 40,
            ),
            action(
              LucideIcons.square,
              'Maximize or restore',
              () async => await windowManager.isMaximized()
                  ? windowManager.unmaximize()
                  : windowManager.maximize(),
              size: 13,
              width: 40,
            ),
            action(LucideIcons.x, 'Close', windowManager.close, width: 42),
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }
}

class Filmstrip extends StatefulWidget {
  final Photo current;
  final List<Photo> photos;
  final ValueChanged<Photo> onOpen;
  const Filmstrip({
    super.key,
    required this.current,
    required this.photos,
    required this.onOpen,
  });
  @override
  State<Filmstrip> createState() => _FilmstripState();
}

class _FilmstripState extends State<Filmstrip> {
  final _controller = ScrollController();
  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(Filmstrip old) {
    super.didUpdateWidget(old);
    if (widget.current.id != old.current.id) _reveal();
  }

  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!_controller.hasClients) return;
    final x =
        widget.photos.indexWhere((p) => p.id == widget.current.id) * 100.0;
    final scroll = _controller.position;
    if (x < scroll.pixels ||
        x + 112 > scroll.pixels + scroll.viewportDimension) {
      _controller.animateTo(
        (x + 56 - scroll.viewportDimension / 2).clamp(
          0,
          scroll.maxScrollExtent,
        ),
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
      );
    }
  });
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
    height: 91,
    decoration: const BoxDecoration(
      color: panel,
      border: Border(top: line),
    ),
    child: Listener(
      onPointerSignal: (event) {
        if (event is PointerScrollEvent &&
            _controller.hasClients &&
            event.scrollDelta.dy != 0) {
          _controller.position.pointerScroll(event.scrollDelta.dy);
        }
      },
      child: ListView.builder(
        controller: _controller,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        scrollDirection: Axis.horizontal,
        itemExtent: 100,
        itemCount: widget.photos.length,
        itemBuilder: (context, index) {
          final photo = widget.photos[index];
          final active = widget.current.id == photo.id;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Tooltip(
              message: photo.name,
              child: InkWell(
                onTap: () => widget.onOpen(photo),
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                      color: active ? gold : Colors.transparent,
                      width: 1.5,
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
                          cacheWidth: 224,
                          gaplessPlayback: true,
                          errorBuilder: (_, _, _) =>
                              const Icon(LucideIcons.imageOff, color: dust),
                        ),
                        if (photo.flag != 0 || photo.rating > 0)
                          Positioned(
                            left: 0,
                            bottom: 0,
                            child: ColoredBox(
                              color: Colors.black54,
                              child: Padding(
                                padding: const EdgeInsets.all(3),
                                child: Row(
                                  children: [
                                    if (photo.flag != 0)
                                      Icon(
                                        photo.flag == 1
                                            ? LucideIcons.flag
                                            : LucideIcons.x,
                                        size: 11,
                                        color: ink,
                                      ),
                                    for (int i = 0; i < photo.rating; i++)
                                      const Icon(
                                        Icons.star,
                                        size: 10,
                                        color: gold,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}
