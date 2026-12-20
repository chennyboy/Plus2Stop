part of 'view.dart';

extension _Grid on _LibraryViewState {
  Widget _grid() => LayoutBuilder(
    builder: (context, box) {
      const inset = 12.0, gap = 10.0;
      final horizontalInset = box.maxWidth >= 780 ? 24.0 : 12.0;
      final width = box.maxWidth - 2 * horizontalInset + gap;
      // Keep a second row visible in short windows without changing the
      // saved thumbnail preference when the window grows again.
      final density = (box.maxHeight / 480).clamp(.8, 1.0);
      final target = math.max(140, (_dragWidth ?? c.tileWidth) * density);
      _columns = math.max(1, (width / (target + gap)).round());
      final height = (width / _columns - gap) * 2 / 3;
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
        _columns,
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
          final bottom = top + height + 2 * inset;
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
        padding: EdgeInsets.symmetric(
          horizontal: horizontalInset,
          vertical: inset,
        ),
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
            position: '${index + 1} of ${photos.length}',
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
    final hint = switch (c.section) {
      LibrarySection.picks => 'Press P on a photo to mark it as a pick.',
      LibrarySection.rejected => 'Press X on a photo to mark it as rejected.',
      LibrarySection.edited => 'Photos you adjust in Develop will appear here.',
      LibrarySection.unrated => 'All your photos have a rating.',
      LibrarySection.recent => 'Photos from your next import will appear here.',
      LibrarySection.all => 'Choose All photos to continue browsing.',
    };
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (empty)
              const Icon(LucideIcons.imagePlus, size: 48, color: _accent)
            else
              Icon(
                filtered ? LucideIcons.search : LucideIcons.album,
                size: 32,
                color: _muted,
              ),
            const SizedBox(height: 20),
            Text(
              empty
                  ? 'Add your first photos'
                  : filtered
                  ? 'No matching photos'
                  : album
                  ? 'This album is empty'
                  : 'No photos here yet',
              textAlign: TextAlign.center,
              style: _text(empty ? 24 : 19, _ink, FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              empty
                  ? 'Drop photos or folders here to start editing.\nYour originals stay where they are.'
                  : filtered
                  ? 'Try another search or lower the rating filter.'
                  : album
                  ? 'Select photos in All photos, then choose Add to album.'
                  : hint,
              style: _text(14, _muted).copyWith(height: 1.5),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size(148, 38),
                backgroundColor: _accent,
                foregroundColor: _back,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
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
    required this.position,
    required this.active,
    required this.selected,
    required this.multi,
    required this.fit,
    required this.select,
    required this.open,
    required this.toggle,
  });
  final Photo photo;
  final String position;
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
    final check = _hover || widget.selected;
    final canToggle = !widget.selected || widget.multi;
    final details = _hover || photo.rating > 0;
    return Semantics(
      button: true,
      selected: widget.selected,
      liveRegion: widget.active,
      label: [
        photo.name,
        widget.position,
        photo.rating == 0
            ? 'Unrated'
            : '${photo.rating} ${photo.rating == 1 ? 'star' : 'stars'}',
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
              color: studio.canvasMatte,
              borderRadius: BorderRadius.circular(4),
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: widget.selected
                    ? _accent
                    : _hover
                    ? Colors.white54
                    : Colors.transparent,
                width: widget.active ? 3 : 1.5,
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
                    top: 10,
                    left: 10,
                    child: _badge(
                      rejected ? LucideIcons.flagOff : LucideIcons.flag,
                      color: rejected ? _red : _ink,
                    ),
                  ),
                if (check)
                  Positioned(
                    right: 0,
                    top: 0,
                    child: Semantics(
                      button: canToggle,
                      label: !canToggle
                          ? null
                          : widget.selected
                          ? 'Remove from selection'
                          : 'Add to selection',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: canToggle ? widget.toggle : null,
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Container(
                            height: 22,
                            width: 22,
                            decoration: BoxDecoration(
                              color: widget.selected ? _accent : Colors.black45,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: widget.selected ? _back : Colors.white,
                              ),
                            ),
                            child: widget.selected
                                ? const Icon(
                                    LucideIcons.check,
                                    color: _back,
                                    size: 15,
                                  )
                                : null,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (details)
                  Positioned(
                    left: 10,
                    right: photo.edited ? 44 : 10,
                    bottom: 10,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_hover)
                          Text(
                            photo.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _text(14, Colors.white),
                          ),
                        if (photo.rating > 0)
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (var i = 0; i < photo.rating; i++)
                                  const Icon(
                                    LucideIcons.star,
                                    color: _ink,
                                    size: 15,
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                if (photo.edited)
                  Positioned(
                    right: 10,
                    bottom: 10,
                    child: _badge(LucideIcons.slidersHorizontal),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _badge(IconData icon, {Color color = _ink}) => Container(
    padding: const EdgeInsets.all(6),
    decoration: BoxDecoration(
      color: const Color(0xb0101010),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Icon(icon, size: 18, color: color),
  );
}
