part of 'view.dart';

// Keep the outline independent from selection and avoid changing the layout
// when keyboard focus enters an icon button or a collection.
Widget _focusFrame(Widget child) => Focus(
  canRequestFocus: false,
  skipTraversal: true,
  child: Builder(
    builder: (context) => DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Focus.of(context).hasFocus
            ? Border.all(color: studio.focusRing, width: 2)
            : null,
      ),
      child: child,
    ),
  ),
);

Widget _button(
  IconData icon,
  String label,
  VoidCallback? tap, {
  bool active = false,
  Color color = _muted,
  double size = 20,
  String? text,
}) {
  final fg = tap == null
      ? _muted.withValues(alpha: .45)
      : active
      ? _accent
      : color;
  return Semantics(
    button: true,
    enabled: tap != null,
    selected: active,
    child: Tooltip(
      message: label,
      child: _focusFrame(
        Material(
          color: active ? _selected : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            onTap: tap,
            hoverColor: studio.raised,
            borderRadius: BorderRadius.circular(8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              child: text == null
                  ? Center(
                      widthFactor: 1,
                      heightFactor: 1,
                      child: Icon(icon, size: size, color: fg),
                    )
                  : Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: size, color: fg),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              text,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _text(13, fg, FontWeight.w500),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      ),
    ),
  );
}

PopupMenuItem<T> _item<T>(
  T value,
  String label, {
  IconData? icon,
  bool checked = false,
  bool destructive = false,
}) => PopupMenuItem<T>(
  value: value,
  height: 44,
  child: Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        if (icon != null)
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Icon(icon, color: destructive ? _red : _muted, size: 18),
          ),
        Expanded(
          child: Text(
            label,
            style: _text(
              13,
              destructive
                  ? _red
                  : checked
                  ? _accent
                  : _ink,
            ),
          ),
        ),
        if (checked) const Icon(LucideIcons.check, color: _accent, size: 18),
      ],
    ),
  ),
);

Widget _menu<T>({
  required IconData icon,
  required String label,
  required List<PopupMenuEntry<T>> Function() items,
  required ValueChanged<T> select,
  String? text,
  bool active = false,
  bool arrow = false,
  double? width,
}) {
  final color = active ? _accent : _ink;
  return _focusFrame(
    PopupMenuButton<T>(
      tooltip: label,
      position: PopupMenuPosition.under,
      offset: const Offset(0, 5),
      color: studio.raised,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(9),
        side: const BorderSide(color: _line),
      ),
      constraints: const BoxConstraints(minWidth: 210, maxWidth: 320),
      itemBuilder: (context) => items(),
      onSelected: select,
      child: Container(
        height: 40,
        width: text == null ? 40 : width,
        padding: EdgeInsets.symmetric(horizontal: text == null ? 0 : 12),
        decoration: BoxDecoration(
          color: active ? _selected : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: text == null ? null : Border.all(color: _outline),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: color),
            if (text != null) ...[
              const SizedBox(width: 9),
              Flexible(
                fit: arrow ? FlexFit.tight : FlexFit.loose,
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _text(13, color),
                ),
              ),
              if (arrow) Icon(LucideIcons.chevronDown, size: 16, color: color),
            ],
          ],
        ),
      ),
    ),
  );
}

enum _More {
  all,
  remove,
  copy,
  paste,
  export,
  advance,
  fit,
  undo,
  smaller,
  larger,
}

extension _Controls on _LibraryViewState {
  Widget _searchField() => Tooltip(
    message: 'Search photos, tags or cameras   ${studio.shortcut('Ctrl+F')}',
    child: TextField(
      focusNode: _typing,
      controller: _search,
      style: _text(),
      cursorColor: _accent,
      textAlignVertical: TextAlignVertical.center,
      onChanged: (q) => c.filter(query: q),
      onSubmitted: (_) => _keys.requestFocus(),
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: _toolbarBackground,
        hintText: 'Search photos',
        hintStyle: _text(13, _muted),
        prefixIcon: const Icon(LucideIcons.search, color: _muted, size: 18),
        prefixIconConstraints: const BoxConstraints.tightFor(
          width: 40,
          height: 40,
        ),
        suffixIcon: c.query.isEmpty
            ? null
            : _button(
                LucideIcons.x,
                'Clear search',
                () => c.filter(query: ''),
                size: 18,
              ),
        suffixIconConstraints: const BoxConstraints.tightFor(
          width: 40,
          height: 40,
        ),
        constraints: const BoxConstraints(minHeight: 40, maxHeight: 60),
        contentPadding: const EdgeInsets.only(right: 8),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: _outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: studio.focusRing, width: 2),
        ),
      ),
    ),
  );

  Widget _toolbar({required bool info, required bool sidebar}) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final scale = MediaQuery.textScalerOf(context).scale(15) / 15;
      final wide = width >= 930 && scale <= 1.25;
      final compact = width < 620 || scale > 1.4;
      final inset = width >= 780 ? 24.0 : 12.0;
      final spacing = SizedBox(width: compact ? 4 : 12);
      return Container(
        height: _headerHeight,
        padding: EdgeInsets.symmetric(horizontal: inset),
        decoration: const BoxDecoration(
          color: _toolbarBackground,
          border: Border(bottom: BorderSide(color: _line)),
        ),
        child: Row(
          children: [
            if (!sidebar) ...[
              _button(
                LucideIcons.panelLeft,
                'Show collections',
                () => _showSidebar(true),
              ),
              spacing,
            ],
            if (!compact || c.isEmpty)
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Tooltip(
                        message: c.title,
                        child: Text(
                          c.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _text(wide ? 19 : 16, _ink, FontWeight.w600),
                        ),
                      ),
                    ),
                    if (!c.isEmpty && wide) ...[
                      const SizedBox(width: 16),
                      Flexible(
                        child: Text(
                          '${c.visible.length} ${c.visible.length == 1 ? 'photo' : 'photos'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _text(13, _muted),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            if (!c.isEmpty) ...[
              if (compact)
                Expanded(child: _searchField())
              else ...[
                spacing,
                SizedBox(
                  width: (width * .26).clamp(165, 276),
                  child: _searchField(),
                ),
              ],
              spacing,
              _menu<int>(
                icon: LucideIcons.listFilter,
                label: 'Filter by rating',
                text: wide
                    ? (c.minimum == 0 ? 'Filters' : '${c.minimum}+')
                    : null,
                width: 112,
                active: c.minimum > 0,
                items: () => [
                  for (var i = 0; i <= 5; i++)
                    _item(
                      i,
                      i == 0
                          ? 'Any rating'
                          : i == 5
                          ? '5 stars'
                          : '$i ${i == 1 ? 'star' : 'stars'} & up',
                      checked: i == c.minimum,
                    ),
                ],
                select: (i) => c.filter(minimum: i),
              ),
              spacing,
              _menu<(PhotoSort, bool)>(
                icon: LucideIcons.arrowUpDown,
                label: 'Sort photos',
                text: wide ? c.sort.label : null,
                width: 196,
                arrow: true,
                items: () => [
                  for (final sort in PhotoSort.values)
                    _item(
                      (
                        sort,
                        sort == c.sort ? c.descending : sort != PhotoSort.name,
                      ),
                      sort.label,
                      checked: c.sort == sort,
                    ),
                  const PopupMenuDivider(),
                  _item(
                    (c.sort, !c.descending),
                    c.descending
                        ? 'Switch to ascending'
                        : 'Switch to descending',
                    icon: LucideIcons.arrowDownUp,
                  ),
                ],
                select: (s) => c.orderBy(s.$1, descending: s.$2),
              ),
              if (c.canUndoCull && !compact) ...[
                spacing,
                _button(
                  LucideIcons.undo2,
                  'Undo rating or flag   ${studio.shortcut('Ctrl+Z')}',
                  c.undoCull,
                ),
              ],
              spacing,
              _button(
                LucideIcons.info,
                info ? 'Hide photo info' : 'Show photo info',
                () => _showInfo(!info),
                active: info,
                size: 22,
              ),
            ],
          ],
        ),
      );
    },
  );

  Widget _addMenu() => _menu<int>(
    icon: LucideIcons.album,
    label: 'Add to album',
    items: () => [
      _item(0, 'New album…', icon: LucideIcons.plus),
      for (final entry in c.albums.entries)
        if (entry.key != c.album)
          _item(entry.key, entry.value, icon: LucideIcons.album),
      if (c.album != null) ...[
        const PopupMenuDivider(),
        _item(-1, 'Remove from album', icon: LucideIcons.minus),
      ],
    ],
    select: (id) {
      if (id == 0) {
        _album(add: true);
      } else {
        c.setMembership(id == -1 ? c.album! : id, _ids, remove: id == -1);
      }
    },
  );

  Widget _more({required bool compact, required bool showSize}) => _menu<_More>(
    icon: LucideIcons.ellipsis,
    label: 'Selection actions',
    items: () => [
      _item(_More.all, 'Select all', icon: LucideIcons.listChecks),
      _item(
        _More.advance,
        'Auto-advance after rating or flag',
        icon: LucideIcons.chevronsRight,
        checked: c.advance,
      ),
      if (c.canUndoCull)
        _item(_More.undo, 'Undo rating or flag', icon: LucideIcons.undo2),
      _item(
        _More.fit,
        c.fit ? 'Fill tiles' : 'Fit entire photos',
        icon: LucideIcons.maximize,
      ),
      if (showSize) ...[
        if (c.tileWidth > 140)
          _item(_More.smaller, 'Smaller thumbnails', icon: LucideIcons.grid3x3),
        if (c.tileWidth < 340)
          _item(_More.larger, 'Larger thumbnails', icon: LucideIcons.grid2x2),
      ],
      if (compact) ...[
        _item(_More.copy, 'Copy edits', icon: LucideIcons.copy),
        if (widget.canPaste)
          _item(_More.paste, 'Paste edits', icon: LucideIcons.clipboardPaste),
        _item(_More.export, 'Export selection', icon: LucideIcons.share),
      ],
      const PopupMenuDivider(),
      _item(
        _More.remove,
        'Remove from library…',
        icon: LucideIcons.trash2,
        destructive: true,
      ),
    ],
    select: (action) {
      switch (action) {
        case _More.all:
          c.selectAll();
        case _More.advance:
          c.toggleAdvance();
        case _More.undo:
          c.undoCull();
        case _More.fit:
          c.setLayout(fit: !c.fit);
        case _More.larger:
          c.setLayout(tileWidth: c.tileWidth + 40);
        case _More.smaller:
          c.setLayout(tileWidth: c.tileWidth - 40);
        case _More.copy:
          widget.onCopy();
        case _More.paste:
          widget.onPaste();
        case _More.export:
          widget.onExport();
        case _More.remove:
          _remove();
      }
    },
  );

  Widget _thumbnailSize() {
    final value = _dragWidth ?? c.tileWidth;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _button(
          LucideIcons.grid3x3,
          'Smaller thumbnails',
          value <= 140 ? null : () => c.setLayout(tileWidth: value - 40),
          size: 17,
        ),
        SizedBox(
          width: 104,
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
            ),
            child: Slider(
              min: 140,
              max: 340,
              value: value,
              activeColor: _muted,
              thumbColor: _ink,
              inactiveColor: _outline,
              semanticFormatterCallback: (v) => 'Thumbnail width ${v.round()}',
              onChanged: _resize,
              onChangeEnd: (v) {
                _dragWidth = null;
                c.setLayout(tileWidth: v);
              },
            ),
          ),
        ),
        _button(
          LucideIcons.grid2x2,
          'Larger thumbnails',
          value >= 340 ? null : () => c.setLayout(tileWidth: value + 40),
        ),
      ],
    );
  }

  Widget _actions() => LayoutBuilder(
    builder: (context, box) {
      final width = box.maxWidth;
      final scale = MediaQuery.textScalerOf(context).scale(15) / 15;
      final showEdit = widget.onEdit != null;
      final showCompare = widget.onCompare != null && c.visible.length > 1;
      final split = width < 610 || (width < 780 && scale > 1.4);
      final wide = width >= 1010 && scale <= 1.25;
      // Keep the transfer commands in the overflow menu until there is
      // enough room beside Edit and Compare to give each button a full target.
      final showSelectionTools =
          width >= (showEdit || showCompare ? 1300 : 720);
      final showSize = wide || (width >= 960 && showSelectionTools);
      final current = c.current!;
      final count = c.selectionCount;
      final selected = c.selected;
      final ratings = RatingBar(
        photo: current,
        rate: _rate,
        flag: _flag,
        mixedRatings: selected.any((p) => p.rating != current.rating),
        mixedFlags: selected.any((p) => p.flag != current.flag),
        compact: !wide && (!split || width < 480),
      );
      final tools = <Widget>[
        _button(LucideIcons.tag, 'Add tag', _tag),
        _addMenu(),
        if (showSelectionTools) ...[
          _button(
            LucideIcons.copy,
            'Copy edits from active photo',
            widget.onCopy,
          ),
          _button(
            LucideIcons.clipboardPaste,
            'Paste edits to selection',
            widget.canPaste ? widget.onPaste : null,
          ),
          _button(LucideIcons.share, 'Export selection', widget.onExport),
        ],
        _more(compact: !showSelectionTools, showSize: !showSize),
      ];
      final showName = wide && count == 1;
      final selection = Expanded(
        child: Tooltip(
          message: showName ? current.name : '$count selected',
          excludeFromSemantics: true,
          child: Text.rich(
            TextSpan(
              text: width >= 780 || split ? '$count selected' : '$count',
              style: _text(13, _ink, FontWeight.w500),
              children: [
                if (showName)
                  TextSpan(
                    text: '   ${current.name}',
                    style: _text(12, _muted),
                  ),
              ],
            ),
            semanticsLabel: showName
                ? '1 selected, ${current.name}'
                : '$count selected',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
      final actions = Row(
        children: [
          selection,
          if (!split) ...[ratings, if (wide) const SizedBox(width: 16)],
          if (showCompare)
            _button(
              LucideIcons.columns2,
              'Compare two photos   Q',
              widget.onCompare,
              text: wide ? 'Compare' : null,
              color: _ink,
            ),
          if (!split) ...tools,
          if (showSize) ...[_separator, _thumbnailSize()],
          if (showEdit) ...[
            const SizedBox(width: 8),
            SizedBox(
              width: scale > 1.4
                  ? 154
                  : wide
                  ? 120
                  : 104,
              height: scale > 1.4 ? 48 : 40,
              child: FilledButton.icon(
                onPressed: widget.onEdit,
                icon: const Icon(LucideIcons.slidersHorizontal, size: 18),
                label: const Text('Edit'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                ),
              ),
            ),
          ],
        ],
      );
      return Container(
        height: split ? 108 : 68,
        padding: EdgeInsets.symmetric(horizontal: wide ? 24 : 10),
        decoration: const BoxDecoration(
          color: _panel,
          border: Border(top: BorderSide(color: _line)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            actions,
            if (split)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  ratings,
                  Row(children: tools),
                ],
              ),
          ],
        ),
      );
    },
  );
}
