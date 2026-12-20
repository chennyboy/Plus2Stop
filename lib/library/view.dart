import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

import '../chrome.dart' show RatingBar;
import '../theme.dart' as studio;
import 'catalog.dart';

part 'controls.dart';
part 'grid.dart';
part 'panels.dart';

const _back = studio.base,
    _panel = studio.panel,
    _line = studio.border,
    _ink = studio.ink,
    _muted = studio.dust,
    _accent = studio.accent,
    _selected = studio.selectedSurface,
    _red = Color(0xffff958a);
const _rule = Divider(color: _line, height: 1, thickness: 1);
const _separator = SizedBox(
  height: 18,
  child: VerticalDivider(width: 13, color: _line, thickness: 1),
);
TextStyle _text([
  double size = 15,
  Color color = _ink,
  FontWeight weight = FontWeight.w400,
]) => TextStyle(
  fontSize: size,
  color: color,
  fontWeight: weight,
  fontFeatures: const [FontFeature.tabularFigures()],
);

enum LibraryPanel { photos, albums, tags }

const _headerHeight = 72.0;
const _outline = studio.fieldEdge;
const _toolbarBackground = Color(0xff171719);
const _collectionsBackground = Color(0xff1b1b1d);

class LibraryView extends StatefulWidget {
  const LibraryView({
    super.key,
    required this.catalog,
    required this.onImport,
    required this.onOpen,
    required this.onExport,
    required this.onPaste,
    required this.onCopy,
    required this.canPaste,
    this.onCompare,
    this.onEdit,
    this.panel = LibraryPanel.photos,
    this.panelRequest = 0,
  });
  final Catalog catalog;
  final VoidCallback onImport, onOpen, onExport, onPaste, onCopy;
  final bool canPaste;
  final VoidCallback? onCompare, onEdit;
  final LibraryPanel panel;

  /// Also reveal a collapsed panel when the same rail button is pressed again.
  final int panelRequest;

  @override
  State<LibraryView> createState() => _LibraryViewState();
}

class _LibraryViewState extends State<LibraryView> {
  Catalog get c => widget.catalog;
  final _keys = FocusNode(debugLabel: 'Library');
  final _typing = FocusNode(debugLabel: 'Search photos');
  late final _search = TextEditingController(text: c.query);
  final _scroll = ScrollController();
  int _columns = 1;
  double _stride = 0;
  Object? _position;
  double? _dragWidth;
  bool _showCollections = true;
  bool _preferCollections = false;
  final _collections = ScrollController();
  final _albumsHeading = GlobalKey();
  final _tagsHeading = GlobalKey();
  List<int> get _ids => c.selected.map((p) => p.id).toList();

  @override
  void initState() {
    super.initState();
    c.addListener(_changed);
    if (widget.panel != LibraryPanel.photos) _revealPanel();
  }

  void _revealPanel() {
    _showCollections = true;
    _preferCollections = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_collections.hasClients) return;
      final target = switch (widget.panel) {
        LibraryPanel.photos => null,
        LibraryPanel.albums => _albumsHeading.currentContext,
        LibraryPanel.tags => _tagsHeading.currentContext,
      };
      if (target == null) {
        _collections.jumpTo(0);
      } else {
        Scrollable.ensureVisible(target);
      }
    });
  }

  @override
  void didUpdateWidget(LibraryView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.panel != oldWidget.panel ||
        widget.panelRequest != oldWidget.panelRequest) {
      _revealPanel();
    }
    if (oldWidget.catalog != c) {
      oldWidget.catalog.removeListener(_changed);
      c.addListener(_changed);
      _search.text = c.query;
      _position = null;
    }
  }

  void _changed() {
    if (c.current == null) _position = null;
    if (_search.text != c.query) _search.text = c.query;
    setState(() {});
  }

  @override
  void dispose() {
    c.removeListener(_changed);
    _keys.dispose();
    _typing.dispose();
    _search.dispose();
    _scroll.dispose();
    _collections.dispose();
    super.dispose();
  }

  void _resize(double width) => setState(() => _dragWidth = width);
  void _showSidebar(bool show) => setState(() {
    _showCollections = show;
    _preferCollections = show;
  });
  void _showInfo(bool show) {
    _preferCollections = false;
    c.setLayout(showInfo: show);
  }

  void _rate(int stars) => c.cull(_ids, stars: stars);
  void _flag(int value) => c.cull(_ids, flag: value);

  void _select(int id) {
    _keys.requestFocus();
    final keyboard = HardwareKeyboard.instance;
    final additive = keyboard.isControlPressed || keyboard.isMetaPressed;
    if (keyboard.isShiftPressed) {
      c.selectRange(id, additive: additive);
    } else if (additive) {
      c.toggle(id);
    } else {
      c.select(id);
    }
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    const handled = KeyEventResult.handled, ignored = KeyEventResult.ignored;
    if (event is KeyUpEvent) return ignored;
    final key = event.logicalKey;
    final keyboard = HardwareKeyboard.instance;
    final ctrl = keyboard.isControlPressed || keyboard.isMetaPressed;
    if (!c.isEmpty && ctrl && key == LogicalKeyboardKey.keyF) {
      _typing.requestFocus();
      _search.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _search.text.length,
      );
      return handled;
    }
    if (_typing.hasFocus) {
      if (key != LogicalKeyboardKey.escape) return ignored;
      c.filter(query: '');
      _keys.requestFocus();
      return handled;
    }
    final current = c.current;
    if (current == null || keyboard.isAltPressed) return ignored;
    if (ctrl) {
      if (key != LogicalKeyboardKey.keyA) return ignored;
      c.selectAll();
      return handled;
    }
    if (key == LogicalKeyboardKey.escape && c.selectionCount > 1) {
      c.select(current.id);
      return handled;
    }
    final index = c.position(current.id);
    final target = switch (key) {
      LogicalKeyboardKey.arrowLeft => index - 1,
      LogicalKeyboardKey.arrowRight => index + 1,
      LogicalKeyboardKey.arrowUp => index - _columns,
      LogicalKeyboardKey.arrowDown => index + _columns,
      LogicalKeyboardKey.home => 0,
      LogicalKeyboardKey.end => c.visible.length - 1,
      _ => null,
    };
    if (target != null && _keys.hasPrimaryFocus) {
      final id = c.visible[target.clamp(0, c.visible.length - 1)].id;
      keyboard.isShiftPressed ? c.selectRange(id) : c.select(id);
      return handled;
    }
    if (event is KeyRepeatEvent) return ignored;
    final rating = int.tryParse(key.keyLabel);
    if (rating != null && rating >= 0 && rating <= 5) {
      _rate(rating);
      return handled;
    }
    if (key == LogicalKeyboardKey.keyP) {
      _flag(1);
    } else if (key == LogicalKeyboardKey.keyX) {
      _flag(-1);
    } else if (key == LogicalKeyboardKey.keyU) {
      _flag(0);
    } else if ((key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter) &&
        _keys.hasPrimaryFocus) {
      widget.onOpen();
    } else {
      return ignored;
    }
    return handled;
  }

  Future<String?> _askName({
    required String title,
    required String label,
    required String action,
    int? rename,
    bool album = false,
    bool search = false,
  }) async {
    String value = rename == null ? '' : c.albums[rename]!;
    final tagging = !search && !album;
    final targets = tagging ? c.selected : const <Photo>[];
    return showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, set) {
          final normalized = value.trim().toLowerCase();
          final duplicate = search
              ? c.searches.any((s) => s.toLowerCase() == normalized)
              : album
              ? c.albums.entries.any(
                  (e) => e.key != rename && e.value.toLowerCase() == normalized,
                )
              : targets.isNotEmpty &&
                    targets.every((photo) => photo.tags.contains(normalized));
          final valid = normalized.isNotEmpty && !duplicate;
          void submit() {
            if (valid) Navigator.pop(context, value.trim());
          }

          return AlertDialog(
            backgroundColor: _panel,
            title: studio.DialogHeading(
              tagging
                  ? LucideIcons.tag
                  : album
                  ? LucideIcons.album
                  : LucideIcons.search,
              title,
            ),
            content: SizedBox(
              width: 320,
              child: TextFormField(
                initialValue: rename == null ? '' : c.albums[rename],
                autofocus: true,
                maxLength: 80,
                style: _text(14),
                decoration: InputDecoration(
                  hintText: label,
                  hintStyle: _text(14, _muted),
                  errorText: duplicate
                      ? tagging
                            ? 'Already tagged'
                            : 'That name already exists'
                      : null,
                ),
                onChanged: (v) => set(() => value = v),
                onFieldSubmitted: (_) => submit(),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: valid ? submit : null,
                child: Text(action),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _album({int? rename, bool add = false}) async {
    final ids = add ? _ids : const <int>[];
    final name = await _askName(
      title: rename != null
          ? 'Rename album'
          : add
          ? 'New album · ${ids.length} selected'
          : 'New album',
      label: 'Album name',
      action: rename != null ? 'Save' : 'Create',
      rename: rename,
      album: true,
    );
    if (!mounted || name == null) return;
    if (rename != null) {
      c.renameAlbum(rename, name);
    } else {
      final album = c.createAlbum(name);
      if (add) c.setMembership(album, ids);
    }
    _keys.requestFocus();
  }

  Future<void> _tag() async {
    final ids = _ids;
    final name = await _askName(
      title: 'Tag ${ids.length == 1 ? 'photo' : '${ids.length} photos'}',
      label: 'Tag name',
      action: 'Add tag',
    );
    if (!mounted || name == null) return;
    c.tagMany(ids, name);
    _keys.requestFocus();
  }

  Future<void> _remove({int? album}) async {
    final ids = _ids;
    final name = album == null ? null : c.albums[album];
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: _panel,
        title: studio.DialogHeading(
          LucideIcons.trash2,
          name == null ? 'Remove from library?' : 'Delete album?',
        ),
        content: SizedBox(
          width: 320,
          child: Text(
            name == null
                ? 'Remove ${ids.length} ${ids.length == 1 ? 'photo' : 'photos'} and their edits, tags and ratings from this catalog? Original files will not be deleted.'
                : 'Delete “$name”? All photos and edits will stay in the library.',
            style: _text(14),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              name == null ? 'Remove' : 'Delete',
              style: _text(14, _red),
            ),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    album == null ? c.removeFromCatalog(ids) : c.deleteAlbum(album);
    _keys.requestFocus();
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _keys,
    autofocus: true,
    onKeyEvent: _key,
    child: Material(
      color: _back,
      child: DefaultTextStyle(
        style: _text(),
        child: LayoutBuilder(
          builder: (context, box) {
            final width = box.maxWidth;
            final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
            final sidebarWidth = (244 * scale).clamp(244.0, 336.0);
            final infoWidth = width >= 1120 ? 320.0 : 286.0;
            // At narrow widths, keep the most recently requested pane next
            // to the grid and return to the previous layout on resize.
            final canShowBoth = width >= sidebarWidth + infoWidth + 540;
            final info =
                c.showInfo == true &&
                !c.isEmpty &&
                width >= 720 &&
                (canShowBoth || !_preferCollections);
            final sidebar =
                _showCollections &&
                width >= sidebarWidth + 408 &&
                (canShowBoth || !info);
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (sidebar) SizedBox(width: sidebarWidth, child: _sidebar()),
                Expanded(
                  key: const ValueKey('library-photos'),
                  child: Column(
                    children: [
                      _toolbar(info: info, sidebar: sidebar),
                      Expanded(child: c.visible.isEmpty ? _empty() : _grid()),
                      if (c.current != null) _actions(),
                    ],
                  ),
                ),
                if (info)
                  SizedBox(width: infoWidth, child: _inspector(c.current)),
              ],
            );
          },
        ),
      ),
    ),
  );
}
