part of 'view.dart';

extension _Grid on _LibraryViewState {
  Widget _grid() => LayoutBuilder(
    builder: (context, box) {
      const inset = 16.0, gap = 10.0;
      final width = box.maxWidth - 2 * inset + gap;
      _columns = math.max(
        1,
        (width / ((_dragWidth ?? c.tileWidth) + gap)).round(),
      );
      final height = (width / _columns - gap) * .71;
      _stride = height + gap;
      final photos = c.visible;
      final active = c.current?.id;
      final position = (
        active,
        c.title,
        c.query,
        c.minimum,
        c.sort,
        c.descending,
        _stride,
        box.maxHeight,
        photos.length,
      );
      if (_position != position) {
        _position = position;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_scroll.hasClients || _position != position) return;
          final index = c.position(active);
          if (index < 0) return;
          final top = (index ~/ _columns) * _stride;
          final bottom = top + height + 4 + inset;
          final scroll = _scroll.position;
          if (top < scroll.pixels) {
            _scroll.jumpTo(top.clamp(0, scroll.maxScrollExtent));
          } else if (bottom > scroll.pixels + scroll.viewportDimension) {
            _scroll.jumpTo(
              (bottom - scroll.viewportDimension).clamp(
                0,
                scroll.maxScrollExtent,
              ),
            );
          }
        });
      }
      return GridView.builder(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(inset, 4, inset, inset),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: _columns,
          mainAxisExtent: height,
          crossAxisSpacing: gap,
          mainAxisSpacing: gap,
        ),
        itemCount: photos.length,
        itemBuilder: (context, index) {
          final photo = photos[index];
          return _Tile(
            key: ValueKey(photo.id),
            photo: photo,
            active: active == photo.id,
            selected: c.isSelected(photo.id),
            multi: c.selectionCount > 1,
            fit: c.fit,
            select: () => _select(photo.id),
            open: widget.onOpen,
            toggle: () {
              _keys.requestFocus();
              c.toggle(photo.id);
            },
          );
        },
      );
    },
  );

  Widget _empty() {
    final empty = c.isEmpty;
    final filtered = c.minimum > 0 || c.query.isNotEmpty;
    final album = c.album != null;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                color: _warm,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(
                empty
                    ? LucideIcons.images
                    : filtered
                    ? LucideIcons.search
                    : LucideIcons.album,
                size: 28,
                color: _gold,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              empty
                  ? 'Bring your photos in'
                  : filtered
                  ? 'No matching photos'
                  : album
                  ? 'This album is empty'
                  : 'No photos here yet',
              textAlign: TextAlign.center,
              style: _text(21, _ink, FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              empty
                  ? 'Drop files here or import from your computer.\nYour originals stay where they are.'
                  : filtered
                  ? 'Try another search or lower the rating filter.'
                  : album
                  ? 'Select photos in All photos, then choose Add to album.'
                  : 'Choose All photos to continue browsing.',
              style: _text(13, _muted).copyWith(height: 1.55),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: _gold,
                foregroundColor: _back,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(7),
                ),
              ),
              onPressed: empty
                  ? widget.onImport
                  : filtered
                  ? () => c.filter(query: '', minimum: 0)
                  : () => c.browse(),
              icon: Icon(
                empty
                    ? LucideIcons.import
                    : filtered
                    ? LucideIcons.x
                    : LucideIcons.images,
                size: 16,
              ),
              label: Text(
                empty
                    ? 'Import photos'
                    : filtered
                    ? 'Clear filters'
                    : 'All photos',
                style: _text(13, _back, FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _thumbnail(Photo photo, {required bool fit}) => Image.file(
  File(photo.thumbnail),
  fit: fit ? BoxFit.contain : BoxFit.cover,
  width: double.infinity,
  height: double.infinity,
  filterQuality: FilterQuality.medium,
  excludeFromSemantics: true,
  errorBuilder: (context, error, stack) => Center(
    child: Tooltip(
      message: 'Preview unavailable · ${photo.name}',
      child: const Icon(LucideIcons.imageOff, color: _muted, size: 23),
    ),
  ),
);

class _Tile extends StatefulWidget {
  const _Tile({
    super.key,
    required this.photo,
    required this.active,
    required this.selected,
    required this.multi,
    required this.fit,
    required this.select,
    required this.open,
    required this.toggle,
  });
  final Photo photo;
  final bool active, selected, multi, fit;
  final VoidCallback select, open, toggle;
  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> {
  bool _hover = false;
  Timer? _first;

  @override
  void dispose() {
    _first?.cancel();
    super.dispose();
  }

  // A standard double-tap recognizer delays single selections by 300 ms.
  void _tap() {
    final keys = HardwareKeyboard.instance;
    if (keys.isControlPressed || keys.isShiftPressed || keys.isMetaPressed) {
      _first?.cancel();
      widget.select();
    } else if (_first?.isActive == true && widget.active && !widget.multi) {
      _first?.cancel();
      widget.open();
    } else {
      _first?.cancel();
      _first = Timer(kDoubleTapTimeout, () => _first = null);
      widget.select();
    }
  }

  @override
  Widget build(BuildContext context) {
    final photo = widget.photo;
    final rejected = photo.flag == -1;
    final check = _hover || (widget.multi && widget.selected);
    final details = _hover || photo.edited || photo.rating > 0;
    return Semantics(
      button: true,
      selected: widget.selected,
      label: [
        photo.name,
        if (photo.rating > 0) '${photo.rating} stars',
        if (rejected) 'Rejected',
        if (photo.flag == 1) 'Picked',
        if (photo.edited) 'Edited',
      ].join(', '),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: _tap,
          behavior: HitTestBehavior.opaque,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: _panel,
              borderRadius: BorderRadius.circular(6),
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: widget.selected
                    ? _gold
                    : _hover
                    ? Colors.white54
                    : Colors.white.withValues(alpha: .07),
                width: widget.active ? 2 : 1,
              ),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                _thumbnail(photo, fit: widget.fit),
                if (rejected) const ColoredBox(color: Color(0x90000000)),
                if (details)
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      height: _hover ? 58 : 40,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Color(0xb0000000)],
                        ),
                      ),
                    ),
                  ),
                if (photo.flag != 0)
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: const Color(0xb0101010),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Icon(
                        rejected ? LucideIcons.x : LucideIcons.flag,
                        color: rejected ? _red : _gold,
                        size: 14,
                      ),
                    ),
                  ),
                if (check)
                  Positioned(
                    right: 2,
                    top: 2,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.toggle,
                      child: Padding(
                        padding: const EdgeInsets.all(7),
                        child: Container(
                          height: 18,
                          width: 18,
                          decoration: BoxDecoration(
                            color: widget.selected ? _gold : Colors.black38,
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                              color: widget.selected ? _gold : Colors.white70,
                            ),
                          ),
                          child: widget.selected
                              ? const Icon(
                                  LucideIcons.check,
                                  color: _back,
                                  size: 14,
                                )
                              : null,
                        ),
                      ),
                    ),
                  ),
                if (details)
                  Positioned(
                    left: 10,
                    right: 10,
                    bottom: 8,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_hover)
                          Text(
                            photo.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _text(12, Colors.white),
                          ),
                        if (photo.rating > 0 || photo.edited)
                          Row(
                            children: [
                              for (var i = 0; i < photo.rating; i++)
                                const Icon(
                                  Icons.star_rounded,
                                  color: _gold,
                                  size: 15,
                                ),
                              const Spacer(),
                              if (photo.edited)
                                const Icon(
                                  LucideIcons.slidersHorizontal,
                                  size: 14,
                                  color: Colors.white,
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
