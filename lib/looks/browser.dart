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
  static const rowHeight = 107.0;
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

  KeyEventResult _key(FocusNode node, KeyEvent e) {
    if (e is KeyUpEvent || HardwareKeyboard.instance.isControlPressed) {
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
    if (searchFocus.hasFocus && k != LogicalKeyboardKey.arrowDown) {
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
      LogicalKeyboardKey.arrowDown: 2,
      LogicalKeyboardKey.arrowUp: -2,
    }[k];
    if (step == null) return KeyEventResult.ignored;
    keys.requestFocus();
    final next = i < 0 ? 0 : (i + step).clamp(0, list.length - 1);
    _try(list[next], pointer: false);
    final pos = (next ~/ 2) * rowHeight + 36;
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

  Widget _tile(LookDefinition l) {
    final active = selected?['id'] == l.id;
    final focus = trying == l.id;
    final starred = stars.contains(l.id);
    final request = <String, dynamic>{
      'op': 'proof',
      'size': 224,
      'path': widget.path,
      'expected': widget.digest,
      'recipe': previewLook(widget.recipe, l),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 3, 4, 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: active ? gold.withValues(alpha: .12) : base,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: focus
                ? ink
                : active
                ? gold
                : border,
            width: 1.5,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Column(
            children: [
              Expanded(
                child: Semantics(
                  button: true,
                  selected: active,
                  label: 'Apply ${l.name}, ${l.group}',
                  child: MouseRegion(
                    onEnter: (_) => _try(l, pointer: true),
                    onExit: (_) {
                      if (mouse && trying == l.id) _cancel();
                    },
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _apply(l),
                      child: ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(5),
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            _Proof(
                              key: ValueKey(ProofCache.key(request)),
                              preview: widget.preview,
                              request: request,
                            ),
                            if (active)
                              const Positioned(
                                top: 4,
                                left: 4,
                                child: Icon(
                                  Icons.check_circle,
                                  size: 17,
                                  color: gold,
                                  shadows: [Shadow(blurRadius: 5)],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 28,
                child: Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () => _apply(l),
                        child: Padding(
                          padding: const EdgeInsets.only(left: 5),
                          child: Text(
                            l.name,
                            style: small.copyWith(
                              color: active ? gold : ink,
                              fontSize: 11.5,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                    if (l.group == myLooks)
                      action(
                        LucideIcons.trash2,
                        'Delete ${l.name}',
                        () {
                          _cancel();
                          widget.onDelete(l);
                        },
                        size: 13,
                        height: 22,
                      ),
                    action(
                      starred ? Icons.star_rounded : Icons.star_border_rounded,
                      '${starred ? 'Unstar' : 'Star'} ${l.name}',
                      () {
                        _cancel();
                        widget.book.star(l.id);
                        setState(() => stars = widget.book.favoriteIds);
                      },
                      active: starred,
                      height: 25,
                      size: 17,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(String name, int count, {bool expanded = false}) => SizedBox(
    height: 36,
    child: InkWell(
      onTap: () => _group(expanded ? '' : name),
      child: Row(
        children: [
          const SizedBox(width: 4),
          Icon(
            expanded ? LucideIcons.chevronDown : LucideIcons.chevronRight,
            size: 14,
            color: expanded ? gold : dust,
          ),
          gap,
          Expanded(
            child: Text(
              name,
              style: text.copyWith(
                fontWeight: FontWeight.w600,
                color: expanded ? gold : ink,
              ),
            ),
          ),
          Text('$count', style: small),
          const SizedBox(width: 9),
        ],
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final list = items;
    final rest = sections.keys.where((g) => g != group).toList();
    final amount = (selected?['amount'] as num?)?.round() ?? 100;
    final open = searching || group.isNotEmpty;
    final rows = (list.length + 1) ~/ 2;
    return Focus(
      focusNode: keys,
      autofocus: true,
      onKeyEvent: _key,
      child: Container(
        width: MediaQuery.sizeOf(context).width < 1080 ? 248 : 288,
        decoration: const BoxDecoration(
          color: panel,
          border: Border(right: line),
        ),
        child: Material(
          color: Colors.transparent,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 5, 6, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Looks',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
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
                      label: 'Save look',
                      height: 29,
                    ),
                    action(LucideIcons.x, 'Hide panel', widget.onClose),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: SizedBox(
                  height: 33,
                  child: TextField(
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
                      hintText: 'Search 100 looks',
                      contentPadding: EdgeInsets.zero,
                      prefixIcon: const Icon(LucideIcons.search, size: 15),
                      prefixIconConstraints: const BoxConstraints(minWidth: 34),
                      suffixIcon: searching
                          ? action(
                              LucideIcons.x,
                              'Clear search',
                              () => _group(group),
                            )
                          : null,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
                child: Row(
                  children: [
                    for (final name in [favorites, recents, myLooks])
                      Expanded(
                        child: InkWell(
                          onTap: () => _group(name),
                          borderRadius: BorderRadius.circular(4),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Text(
                              name,
                              style: small.copyWith(
                                color: group == name && !searching
                                    ? gold
                                    : dust,
                                fontSize: 11.5,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: Scrollbar(
                  controller: scroll,
                  child: CustomScrollView(
                    controller: scroll,
                    cacheExtent: 70,
                    slivers: [
                      if (open)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: _header(
                              searching ? 'Matches' : group,
                              list.length,
                              expanded: true,
                            ),
                          ),
                        ),
                      if (open && list.isEmpty)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              searching
                                  ? 'No looks match your search.'
                                  : group == favorites
                                  ? 'Star a look to keep it here.'
                                  : group == recents
                                  ? 'Applied looks will appear here.'
                                  : 'Save a look to reuse it on other photos.',
                              style: small,
                            ),
                          ),
                        ),
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        sliver: SliverFixedExtentList.builder(
                          itemExtent: rowHeight,
                          itemCount: rows,
                          itemBuilder: (context, i) => Row(
                            children: [
                              Expanded(child: _tile(list[i * 2])),
                              Expanded(
                                child: i * 2 + 1 < list.length
                                    ? _tile(list[i * 2 + 1])
                                    : const SizedBox(),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (!searching)
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(8, 4, 8, 10),
                          sliver: SliverList.builder(
                            itemCount: rest.length,
                            itemBuilder: (context, i) =>
                                _header(rest[i], sections[rest[i]]!.length),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 1),
              if (selected != null) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 5, 6, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          selected!['name'],
                          overflow: TextOverflow.ellipsis,
                          style: text.copyWith(color: gold),
                        ),
                      ),
                      action(
                        LucideIcons.x,
                        'Remove look',
                        () {
                          _cancel();
                          widget.onRemove();
                        },
                        label: 'Remove look',
                        height: 26,
                        size: 13,
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                  child: SizedBox(
                    height: 32,
                    child: Row(
                      children: [
                        const Text('Amount', style: small),
                        Expanded(
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 2,
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 6,
                              ),
                              overlayShape: const RoundSliderOverlayShape(
                                overlayRadius: 13,
                              ),
                            ),
                            child: Slider(
                              value: amount.toDouble(),
                              max: 100,
                              divisions: 100,
                              semanticFormatterCallback: (v) =>
                                  'Amount ${v.round()}%',
                              onChanged: (v) {
                                _cancel();
                                widget.onAmount(v.round(), false);
                              },
                              onChangeEnd: (v) =>
                                  widget.onAmount(v.round(), true),
                            ),
                          ),
                        ),
                        Text('$amount%', style: text),
                      ],
                    ),
                  ),
                ),
              ] else
                const Padding(
                  padding: EdgeInsets.all(9),
                  child: Text(
                    'Hover to preview   ·   Click to apply',
                    style: small,
                  ),
                ),
            ],
          ),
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
