import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../chrome.dart';
import '../edits.dart';
import '../preview.dart';
import 'catalog.dart';

class LookBrowser extends StatefulWidget {
  const LookBrowser({
    super.key,
    required this.book,
    required this.preview,
    required this.path,
    required this.digest,
    required this.recipe,
    required this.onPreview,
    required this.onApply,
    required this.onAmount,
    required this.onRemove,
    required this.onSave,
    required this.onClose,
    required this.onDelete,
  });
  final EditBook book;
  final Preview preview;
  final String path;
  final String? digest;
  final Recipe recipe;
  final ValueChanged<LookDefinition?> onPreview;
  final ValueChanged<LookDefinition> onApply, onDelete;
  final void Function(int, bool) onAmount;
  final VoidCallback onRemove, onSave, onClose;
  @override
  State<LookBrowser> createState() => _LookBrowserState();
}

class _LookBrowserState extends State<LookBrowser> {
  bool? gridPreference;
  final scroll = ScrollController();
  final input = TextEditingController();
  final keys = FocusNode(debugLabel: 'Looks');
  final searchFocus = FocusNode();
  late String group = widget.book.lastGroup;
  late List<LookDefinition> custom;
  late List<String> stars = widget.book.favoriteIds;
  late List<String> recent = widget.book.recentIds;
  final sections = groups();
  String? trying;
  bool mouse = false;
  Timer? hover;
  bool get searching => input.text.trim().isNotEmpty;
  Recipe? get selected => widget.recipe['look'];
  List<LookDefinition> get items {
    if (searching) {
      return [
        ...search(input.text),
        ...custom.where((e) => e.matches(input.text)),
      ];
    }
    if (group == myLooks) return custom;
    if (group == favorites || group == recents) {
      final map = {
        for (final l in [...builtIns, ...custom]) l.id: l,
      };
      return [for (final id in group == favorites ? stars : recent) ?map[id]];
    }
    return sections[group] ?? [];
  }

  late int stylesRevision;
  @override
  void initState() {
    super.initState();
    stylesRevision = widget.book.stylesRevision;
    custom = widget.book.customLooks;
    keys.requestFocus();
  }

  @override
  void didUpdateWidget(LookBrowser old) {
    super.didUpdateWidget(old);
    if (!identical(widget.recipe, old.recipe)) {
      hover?.cancel();
      trying = null;
      recent = widget.book.recentIds;
    }
    if (stylesRevision != widget.book.stylesRevision) {
      stylesRevision = widget.book.stylesRevision;
      final saved = widget.book.customLooks;
      if (saved.length != custom.length) {
        if (saved.length > custom.length) {
          group = myLooks;
          input.clear();
          _top();
        }
        custom = saved;
        stars = widget.book.favoriteIds;
        recent = widget.book.recentIds;
      }
    }
  }

  @override
  void dispose() {
    hover?.cancel();
    scroll.dispose();
    input.dispose();
    keys.dispose();
    searchFocus.dispose();
    super.dispose();
  }

  void _top() {
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  void _cancel() {
    hover?.cancel();
    if (trying == null) return;
    setState(() => trying = null);
    widget.onPreview(null);
  }

  void _group(String name) {
    _cancel();
    keys.requestFocus();
    input.clear();
    _top();
    setState(() {
      group = name;
      if (name.isNotEmpty) widget.book.lastGroup = name;
    });
  }

  void _try(LookDefinition l, {required bool pointer}) {
    hover?.cancel();
    mouse = pointer;
    setState(() => trying = l.id);
    if (pointer) {
      hover = Timer(
        const Duration(milliseconds: 85),
        () => widget.onPreview(l),
      );
    } else {
      widget.onPreview(l);
    }
  }

  void _apply(LookDefinition l) {
    hover?.cancel();
    keys.requestFocus();
    setState(() => trying = null);
    widget.onApply(l);
  }

  KeyEventResult _key(KeyEvent e, int columns, double rowHeight) {
    if (e is KeyUpEvent ||
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.escape) {
      if (trying != null) {
        _cancel();
      } else if (searchFocus.hasFocus || searching) {
        _group(group);
      } else {
        widget.onClose();
      }
      return KeyEventResult.handled;
    }
    if (!keys.hasPrimaryFocus &&
        !(searchFocus.hasFocus && k == LogicalKeyboardKey.arrowDown)) {
      return KeyEventResult.ignored;
    }
    final list = items;
    if (list.isEmpty) return KeyEventResult.ignored;
    final i = list.indexWhere((l) => l.id == (trying ?? selected?['id']));
    if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter) {
      if (e is KeyDownEvent) _apply(list[i < 0 ? 0 : i]);
      return KeyEventResult.handled;
    }
    final step = {
      LogicalKeyboardKey.arrowRight: 1,
      LogicalKeyboardKey.arrowLeft: -1,
      LogicalKeyboardKey.arrowDown: columns,
      LogicalKeyboardKey.arrowUp: -columns,
    }[k];
    if (step == null) return KeyEventResult.ignored;
    keys.requestFocus();
    final next = i < 0 ? 0 : (i + step).clamp(0, list.length - 1);
    _try(list[next], pointer: false);
    if (!scroll.hasClients) return KeyEventResult.handled;
    final pos = (next ~/ columns) * rowHeight;
    final viewport = scroll.position.viewportDimension;
    if (pos < scroll.offset || pos + rowHeight > scroll.offset + viewport) {
      scroll.jumpTo(
        (pos - viewport / 2 + rowHeight / 2).clamp(
          0.0,
          scroll.position.maxScrollExtent,
        ),
      );
    }
    return KeyEventResult.handled;
  }

  Widget _tile(LookDefinition look, bool grid, bool large) {
    final applied = selected?['id'] == look.id;
    final previewing = trying == look.id;
    final favorite = stars.contains(look.id);
    final request = <String, dynamic>{
      'op': 'proof',
      'size': 224,
      'path': widget.path,
      'expected': widget.digest,
      'recipe': previewLook(widget.recipe, look),
    };
    final proof = ClipRRect(
      borderRadius: BorderRadius.circular(5),
      child: Stack(
        fit: StackFit.expand,
        children: [
          _Proof(
            key: ValueKey(ProofCache.key(request)),
            preview: widget.preview,
            request: request,
          ),
          if (applied)
            const Align(
              alignment: Alignment.topLeft,
              child: ColoredBox(
                color: accent,
                child: Padding(
                  padding: EdgeInsets.all(2),
                  child: Icon(LucideIcons.check, size: 15, color: base),
                ),
              ),
            ),
        ],
      ),
    );
    final name = Text(
      look.name,
      maxLines: large ? 2 : 1,
      overflow: TextOverflow.ellipsis,
      style: text.copyWith(
        fontWeight: applied ? FontWeight.w600 : FontWeight.w400,
        color: applied || previewing ? ink : dust,
      ),
    );
    final star = Semantics(
      toggled: favorite,
      child: action(
        LucideIcons.star,
        '${favorite ? 'Unstar' : 'Star'} ${look.name}',
        () {
          _cancel();
          widget.book.star(look.id);
          setState(() => stars = widget.book.favoriteIds);
        },
        active: favorite,
        size: 18,
        width: 40,
        height: 40,
      ),
    );
    final remove = look.group == myLooks
        ? action(
            LucideIcons.trash2,
            'Delete ${look.name}',
            () {
              _cancel();
              widget.onDelete(look);
            },
            size: 18,
            width: 40,
            height: 40,
          )
        : null;
    Widget target(Widget child) => Semantics(
      selected: applied,
      button: true,
      label: 'Apply ${look.name}, ${look.group}',
      child: Tooltip(
        message: look.name,
        excludeFromSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onHover: (inside) {
            if (inside) {
              _try(look, pointer: true);
            } else if (mouse && trying == look.id) {
              _cancel();
            }
          },
          onTap: () => _apply(look),
          child: ExcludeSemantics(child: child),
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: grid ? 3 : 0, vertical: 2),
      child: Material(
        color: applied ? raised : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(7),
          side: BorderSide(
            color: previewing ? focusRing : Colors.transparent,
            width: 2,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: grid
              ? Stack(
                  fit: StackFit.expand,
                  children: [
                    target(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: proof),
                          SizedBox(
                            height: 40,
                            child: Padding(
                              padding: const EdgeInsets.only(
                                right: 40,
                                left: 2,
                              ),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: name,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned(right: 0, bottom: 0, child: star),
                    if (remove != null)
                      Positioned(
                        right: 0,
                        top: 0,
                        child: Material(
                          color: Colors.black87,
                          borderRadius: BorderRadius.circular(5),
                          child: remove,
                        ),
                      ),
                  ],
                )
              : Row(
                  children: [
                    Expanded(
                      child: target(
                        Row(
                          children: [
                            SizedBox(width: 43, height: 32, child: proof),
                            gap,
                            Expanded(child: name),
                          ],
                        ),
                      ),
                    ),
                    ?remove,
                    star,
                  ],
                ),
        ),
      ),
    );
  }

  Widget _groups(int count) {
    final groups = [favorites, recents, myLooks, ...sections.keys];
    return PopupMenuButton<String>(
      tooltip: 'Browse look groups',
      initialValue: group,
      onSelected: _group,
      itemBuilder: (context) => [
        for (final name in groups)
          PopupMenuItem(
            value: name,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (group == name) const Icon(LucideIcons.check, size: 18),
              ],
            ),
          ),
      ],
      child: Container(
        constraints: const BoxConstraints(minHeight: 42),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: base,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: fieldEdge),
        ),
        child: Row(
          children: [
            const Icon(LucideIcons.folders, size: 18),
            gap,
            Expanded(
              child: Text(
                searching ? 'Matches' : group,
                style: text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            gap,
            Text('$count', style: small),
            gap,
            const Icon(LucideIcons.chevronDown, size: 16),
          ],
        ),
      ),
    );
  }

  Widget _empty() {
    final (icon, message) = searching
        ? (LucideIcons.search, 'No looks match your search.')
        : switch (group) {
            favorites => (LucideIcons.star, 'Star a look to keep it here.'),
            recents => (LucideIcons.clock, 'Applied looks will appear here.'),
            _ => (
              LucideIcons.bookmark,
              'Save a look to reuse it on other photos.',
            ),
          };
    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Icon(icon, color: dust, size: 24),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: small.copyWith(height: 1.4),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => _group(searching ? group : mono),
            child: Text(searching ? 'Clear search' : 'Browse looks'),
          ),
        ],
      ),
    );
  }

  Widget _footer(List<LookDefinition> list, bool large) {
    final amount = (selected?['amount'] as num?)?.round() ?? 100;
    final candidate = !mouse
        ? list.where((l) => l.id == trying).firstOrNull
        : null;
    final remove = OutlinedButton(
      onPressed: () {
        _cancel();
        widget.onRemove();
      },
      child: Text(
        large ? 'Remove' : 'Remove look',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
    final apply = FilledButton(
      onPressed: candidate == null ? widget.onClose : () => _apply(candidate),
      child: Text(candidate != null ? 'Apply' : 'Done'),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Divider(height: 1),
          const SizedBox(height: 10),
          if (selected != null) ...[
            Row(
              children: [
                Expanded(
                  child: Tooltip(
                    message: 'Amount of ${selected!['name']}',
                    child: Text(
                      large ? 'Amount' : 'Amount  ·  ${selected!['name']}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text,
                    ),
                  ),
                ),
                gap,
                Text('$amount%', style: text),
              ],
            ),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                activeTrackColor: ink,
                inactiveTrackColor: fieldEdge,
                activeTickMarkColor: Colors.transparent,
                inactiveTickMarkColor: Colors.transparent,
                thumbColor: ink,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
              ),
              child: Slider(
                value: amount.toDouble(),
                max: 100,
                divisions: 100,
                semanticFormatterCallback: (v) => 'Amount ${v.round()}%',
                onChanged: (v) {
                  _cancel();
                  widget.onAmount(v.round(), false);
                },
                onChangeEnd: (v) => widget.onAmount(v.round(), true),
              ),
            ),
            Row(
              children: [
                Expanded(flex: 6, child: remove),
                const SizedBox(width: 12),
                Expanded(flex: 5, child: apply),
              ],
            ),
          ] else if (candidate != null)
            SizedBox(width: double.infinity, child: apply)
          else
            const Text(
              'Hover to preview or click to apply',
              style: small,
              textAlign: TextAlign.center,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = items;
    final scale = MediaQuery.textScalerOf(context).scale(15) / 15;
    return SizedBox(
      width: 340,
      child: Material(
        color: panel,
        child: LayoutBuilder(
          builder: (context, bounds) {
            final large = scale > 1.3 || bounds.maxWidth < 300;
            // Compact windows can display more proofs side-by-side. The user
            // may switch to the named list or back to large proofs at any time.
            final grid = !large && (gridPreference ?? bounds.maxHeight < 660);
            final columns = grid ? 2 : 1;
            final rowHeight = grid
                ? 124.0
                : large
                ? 52.0 * scale
                : 50.0;
            final horizontal = bounds.maxHeight < 660 || large ? 12.0 : 22.0;
            return Focus(
              focusNode: keys,
              autofocus: true,
              onKeyEvent: (_, event) => _key(event, columns, rowHeight),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: horizontal),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: bounds.maxHeight < 660 ? 58 : 74,
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Looks',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.copyWith(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          action(
                            LucideIcons.plus,
                            selected == null
                                ? 'Save global adjustments'
                                : 'Save this treatment and amount',
                            () {
                              _cancel();
                              widget.onSave();
                            },
                            label: large ? null : 'Save look',
                            compact: true,
                          ),
                          action(LucideIcons.x, 'Hide panel', widget.onClose),
                        ],
                      ),
                    ),
                    TextField(
                      controller: input,
                      focusNode: searchFocus,
                      style: text,
                      onChanged: (_) {
                        _cancel();
                        _top();
                        setState(() {});
                      },
                      onSubmitted: (_) {
                        if (items.isNotEmpty) _apply(items.first);
                      },
                      decoration: InputDecoration(
                        hintText: 'Search looks',
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 10,
                        ),
                        prefixIcon: const Icon(LucideIcons.search, size: 18),
                        prefixIconConstraints: const BoxConstraints.tightFor(
                          width: 40,
                          height: 42,
                        ),
                        suffixIconConstraints: const BoxConstraints.tightFor(
                          width: 40,
                          height: 42,
                        ),
                        suffixIcon: input.text.isNotEmpty
                            ? action(
                                LucideIcons.x,
                                'Clear search',
                                () => _group(group),
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _groups(list.length),
                    SizedBox(
                      height: 54,
                      child: Row(
                        children: [
                          if (!large)
                            Expanded(
                              child: Text(
                                'Preview',
                                style: small.copyWith(
                                  fontWeight: FontWeight.w500,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          Flexible(
                            flex: large ? 1 : 2,
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: action(
                                LucideIcons.star,
                                'Show favorites',
                                () => _group(favorites),
                                active: !searching && group == favorites,
                                label: 'Favorites',
                                compact: true,
                              ),
                            ),
                          ),
                          if (!large)
                            action(
                              grid ? LucideIcons.list : LucideIcons.grid2x2,
                              grid ? 'Show look list' : 'Show larger previews',
                              () {
                                _cancel();
                                _top();
                                setState(() => gridPreference = !grid);
                                keys.requestFocus();
                              },
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: list.isEmpty
                          ? _empty()
                          : Scrollbar(
                              controller: scroll,
                              child: ListView.builder(
                                controller: scroll,
                                cacheExtent: 48,
                                itemExtent: rowHeight,
                                itemCount: (list.length / columns).ceil(),
                                itemBuilder: (context, i) => Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    for (
                                      int j = i * columns;
                                      j < (i + 1) * columns;
                                      j++
                                    )
                                      Expanded(
                                        child: j < list.length
                                            ? _tile(list[j], grid, large)
                                            : const SizedBox.shrink(),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                    ),
                    _footer(list, large),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Proof extends StatefulWidget {
  const _Proof({
    required super.key,
    required this.preview,
    required this.request,
  });
  final Preview preview;
  final Recipe request;
  @override
  State<_Proof> createState() => _ProofState();
}

class _ProofState extends State<_Proof> {
  ui.Image? image;
  bool failed = false;
  VoidCallback? cancel;
  @override
  void initState() {
    super.initState();
    load();
  }

  void load() {
    if (widget.request['expected'] == null) {
      failed = true;
      return;
    }
    cancel = widget.preview.proofs.request(
      (widget.key as ValueKey<String>).value,
      widget.request,
      (frame) {
        setState(() {
          image = frame;
          failed = frame == null;
          if (!failed) widget.preview.submitted('proof');
        });
      },
    );
  }

  @override
  void dispose() {
    cancel?.call();
    image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => image != null
      ? RawImage(image: image, fit: BoxFit.cover)
      : failed
      ? const Tooltip(
          message: 'Preview unavailable',
          child: Icon(LucideIcons.imageOff, color: dust, size: 19),
        )
      : const ColoredBox(color: border);
}
