part of 'view.dart';

Widget _button(
  IconData icon,
  String label,
  VoidCallback? tap, {
  bool active = false,
  Color color = _muted,
  double width = 32,
  double size = 16,
  String? text,
}) {
  final fg = tap == null
      ? const Color(0xff61646a)
      : active
      ? _gold
      : color;
  return Tooltip(
    message: label,
    child: Material(
      color: active ? _warm : Colors.transparent,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        onTap: tap,
        borderRadius: BorderRadius.circular(6),
        child: SizedBox(
          height: 32,
          width: text == null ? width : null,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (text != null) const SizedBox(width: 12),
              Icon(icon, size: size, color: fg),
              if (text != null)
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 11, right: 9),
                    child: Text(
                      text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _text(12, fg, FontWeight.w500),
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

PopupMenuItem<T> _item<T>(
  T value,
  String label, {
  IconData? icon,
  bool checked = false,
  bool destructive = false,
}) => PopupMenuItem<T>(
  value: value,
  height: 38,
  child: Row(
    children: [
      if (icon != null)
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: Icon(icon, color: destructive ? _red : _muted, size: 15),
        ),
      Expanded(
        child: Text(
          label,
          overflow: TextOverflow.ellipsis,
          style: _text(
            13,
            destructive
                ? _red
                : checked
                ? _gold
                : _ink,
          ),
        ),
      ),
      if (checked) const Icon(LucideIcons.check, color: _gold, size: 15),
    ],
  ),
);

Widget _menu<T>({
  required IconData icon,
  required String label,
  required List<PopupMenuEntry<T>> Function() items,
  required ValueChanged<T> select,
  String? text,
  bool active = false,
  double width = 32,
}) {
  final color = active ? _gold : _muted;
  return PopupMenuButton<T>(
    tooltip: label,
    position: PopupMenuPosition.under,
    offset: const Offset(0, 5),
    color: _panel,
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(9),
      side: const BorderSide(color: _line),
    ),
    constraints: const BoxConstraints(minWidth: 186, maxWidth: 270),
    itemBuilder: (context) => items(),
    onSelected: select,
    child: Container(
      height: 32,
      width: text == null ? width : null,
      padding: EdgeInsets.symmetric(horizontal: text == null ? 0 : 9),
      decoration: BoxDecoration(
        color: active ? _warm : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 16, color: color),
          if (text != null) ...[
            const SizedBox(width: 7),
            Text(text, style: _text(12, active ? _gold : _ink)),
            const SizedBox(width: 6),
            Icon(LucideIcons.chevronDown, size: 13, color: color),
          ],
        ],
      ),
    ),
  );
}

enum _More { all, remove, copy, paste, export }

extension _Controls on _LibraryViewState {
  Widget _toolbar({required bool info, required bool sidebar}) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final wide = width >= 775;
      final labelSort = width >= 660;
      final filter = c.minimum == 0 ? 'Rating' : '${c.minimum}★ & up';
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 14, 10),
        child: Row(
          children: [
            if (!sidebar)
              _menu<LibrarySection>(
                icon: LucideIcons.panelLeft,
                label: 'Collections',
                items: () => [
                  for (final section in LibrarySection.values)
                    _item(section, section.label),
                ],
                select: (s) => c.browse(section: s),
              ),
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      c.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _text(wide ? 18 : 16, _ink, FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Text('${c.visible.length}', style: _text(12, _muted)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: (width * .28).clamp(115, 290),
              height: 32,
              child: TextField(
                focusNode: _typing,
                controller: _search,
                style: _text(13),
                cursorColor: _gold,
                textAlignVertical: TextAlignVertical.center,
                onChanged: (q) => c.filter(query: q),
                onSubmitted: (_) => _keys.requestFocus(),
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  fillColor: _panel,
                  hintText: wide
                      ? 'Search photos, tags, cameras'
                      : 'Search photos',
                  hintStyle: _text(12, _muted),
                  prefixIcon: const Icon(
                    LucideIcons.search,
                    color: _muted,
                    size: 15,
                  ),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 34,
                    minHeight: 32,
                  ),
                  suffixIcon: c.query.isEmpty
                      ? null
                      : _button(
                          LucideIcons.x,
                          'Clear search',
                          () => c.filter(query: ''),
                          size: 14,
                        ),
                  suffixIconConstraints: const BoxConstraints(
                    maxHeight: 30,
                    maxWidth: 32,
                  ),
                  constraints: const BoxConstraints.tightFor(height: 32),
                  contentPadding: const EdgeInsets.fromLTRB(0, 6, 6, 6),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(7),
                    borderSide: const BorderSide(color: _line),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(7),
                    borderSide: const BorderSide(color: _line),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(7),
                    borderSide: const BorderSide(color: _gold),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            _menu<int>(
              icon: LucideIcons.star,
              label: 'Filter by rating',
              text: wide ? filter : null,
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
            _menu<(PhotoSort, bool)>(
              icon: c.descending
                  ? LucideIcons.arrowDownWideNarrow
                  : LucideIcons.arrowUpNarrowWide,
              label: 'Sort photos',
              text: labelSort ? c.sort.label : null,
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
                  c.descending ? 'Switch to ascending' : 'Switch to descending',
                  icon: LucideIcons.arrowDownUp,
                ),
              ],
              select: (s) => c.orderBy(s.$1, descending: s.$2),
            ),
            if (!c.isEmpty) ...[
              if (c.canUndoCull && MediaQuery.sizeOf(context).width >= 1150)
                _button(
                  LucideIcons.undo2,
                  'Undo rating or flag   Ctrl+Z',
                  c.undoCull,
                ),
              if (widget.onCompare != null && c.visible.length > 1)
                _button(
                  LucideIcons.columns2,
                  'Compare two photos   Q',
                  widget.onCompare,
                ),
              _separator,
              _button(
                LucideIcons.panelRight,
                info ? 'Hide photo info' : 'Show photo info',
                () => c.setLayout(showInfo: !info),
                active: info,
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

  Widget _more(bool compact) => _menu<_More>(
    icon: LucideIcons.ellipsis,
    label: 'Selection actions',
    items: () => [
      _item(_More.all, 'Select all', icon: LucideIcons.listChecks),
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

  Widget _actions() => LayoutBuilder(
    builder: (context, box) {
      final compact = box.maxWidth < 665;
      final current = c.current!;
      final count = c.selectionCount;
      final selected = c.selected;
      final rating = selected.every((p) => p.rating == current.rating)
          ? current.rating
          : 0;
      final flag = selected.every((p) => p.flag == current.flag)
          ? current.flag
          : 0;
      return Container(
        height: 48,
        decoration: const BoxDecoration(
          color: _panel,
          border: Border(top: BorderSide(color: _line)),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          primary: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: box.maxWidth),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const SizedBox(width: 16),
                    Text(
                      '$count selected',
                      style: _text(12, count > 1 ? _gold : _muted),
                    ),
                    _separator,
                    for (var i = 1; i <= 5; i++)
                      _button(
                        i <= rating ? Icons.star_rounded : LucideIcons.star,
                        '${i == rating ? 'Clear rating' : 'Rate $i'}  ·  ${i == rating ? 0 : i}',
                        () => _rate(i == rating ? 0 : i),
                        color: i <= rating ? _gold : _muted,
                        width: compact ? 22 : 24,
                        size: i <= rating ? 19 : 15,
                      ),
                    _separator,
                    _button(
                      LucideIcons.flag,
                      flag == 1 ? 'Clear pick  ·  U' : 'Pick  ·  P',
                      () => _flag(flag == 1 ? 0 : 1),
                      active: flag == 1,
                    ),
                    _button(
                      LucideIcons.ban,
                      flag == -1 ? 'Clear reject  ·  U' : 'Reject  ·  X',
                      () => _flag(flag == -1 ? 0 : -1),
                      color: flag == -1 ? _red : _muted,
                    ),
                    _separator,
                    _button(LucideIcons.tag, 'Add tag', _tag),
                    _addMenu(),
                    if (!compact) ...[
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
                      _button(
                        LucideIcons.share,
                        'Export selection',
                        widget.onExport,
                      ),
                    ],
                    _more(compact),
                  ],
                ),
                Row(
                  children: [
                    _button(
                      c.fit ? LucideIcons.maximize : LucideIcons.minimize,
                      c.fit ? 'Fill tiles' : 'Fit entire photos',
                      () => c.setLayout(fit: !c.fit),
                    ),
                    SizedBox(
                      width: compact ? 90 : 116,
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 3,
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 5,
                          ),
                          overlayShape: const RoundSliderOverlayShape(
                            overlayRadius: 12,
                          ),
                        ),
                        child: Slider(
                          min: 140,
                          max: 340,
                          value: _dragWidth ?? c.tileWidth,
                          activeColor: _gold,
                          inactiveColor: const Color(0xff45484d),
                          semanticFormatterCallback: (v) =>
                              'Thumbnail width ${v.round()}',
                          onChanged: _resize,
                          onChangeEnd: (v) {
                            _dragWidth = null;
                            c.setLayout(tileWidth: v);
                          },
                        ),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(right: 16),
                      child: Icon(
                        LucideIcons.layoutGrid,
                        size: 15,
                        color: _muted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
