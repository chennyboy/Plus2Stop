import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;

import 'catalog.dart';

part 'controls.dart';
part 'grid.dart';
part 'panels.dart';

const _back = Color(0xff141517),
    _panel = Color(0xff1c1e21),
    _line = Color(0xff303236),
    _ink = Color(0xffeff0f2),
    _muted = Color(0xffa1a5ad),
    _gold = Color(0xffe6b878),
    _warm = Color(0xff39332c),
    _red = Color(0xffff958a);
const _rule = Divider(color: _line, height: 1, thickness: 1);
const _separator = SizedBox(
  height: 18,
  child: VerticalDivider(width: 17, color: _line, thickness: 1),
);
TextStyle _text([
  double size = 13,
  Color color = _ink,
  FontWeight weight = FontWeight.w400,
]) => TextStyle(
  fontFamily: 'Segoe UI',
  fontSize: size,
  color: color,
  fontWeight: weight,
  letterSpacing: 0,
);
Widget _label(String text) => Text(
  text.toUpperCase(),
  style: _text(10.5, _muted, FontWeight.w600).copyWith(letterSpacing: 1.25),
);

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
  });
  final Catalog catalog;
  final VoidCallback onImport, onOpen, onExport, onPaste, onCopy;
  final bool canPaste;
  final VoidCallback? onCompare;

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
  List<int> get _ids => c.selected.map((p) => p.id).toList();

  @override
  void initState() {
    super.initState();
    c.addListener(_changed);
  }

  @override
  void didUpdateWidget(LibraryView oldWidget) {
    super.didUpdateWidget(oldWidget);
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
    super.dispose();
  }

  void _resize(double width) => setState(() => _dragWidth = width);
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
    if (ctrl && key == LogicalKeyboardKey.keyF) {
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
    } else if (key == LogicalKeyboardKey.enter && _keys.hasPrimaryFocus) {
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
    return showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, set) {
          final duplicate = search
              ? c.searches.any(
                  (s) => s.toLowerCase() == value.trim().toLowerCase(),
                )
              : album &&
                    c.albums.entries.any(
                      (e) =>
                          e.key != rename &&
                          e.value.toLowerCase() == value.trim().toLowerCase(),
                    );
          final valid = value.trim().isNotEmpty && !duplicate;
          void submit() {
            if (valid) Navigator.pop(context, value.trim());
          }

          return AlertDialog(
            backgroundColor: _panel,
            title: Text(title, style: _text(18, _ink, FontWeight.w600)),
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
                  errorText: duplicate ? 'That name already exists' : null,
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
        title: Text(
          name == null ? 'Remove from library?' : 'Delete album?',
          style: _text(18, _ink, FontWeight.w600),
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
            final info =
                (c.showInfo ?? box.maxWidth >= 1240) &&
                !c.isEmpty &&
                box.maxWidth >= 720;
            final sidebar = box.maxWidth >= (info ? 940 : 700);
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (sidebar)
                  SizedBox(
                    width: box.maxWidth >= 1350 ? 212 : 188,
                    child: _sidebar(),
                  ),
                Expanded(
                  child: Column(
                    children: [
                      _toolbar(info: info, sidebar: sidebar),
                      Expanded(child: c.visible.isEmpty ? _empty() : _grid()),
                      if (c.current != null) _actions(),
                    ],
                  ),
                ),
                if (info)
                  SizedBox(
                    width: box.maxWidth >= 1350 ? 252 : 230,
                    child: c.current == null
                        ? _inspectorPlaceholder()
                        : _inspector(c.current!),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );
}
