part of 'view.dart';

extension _Panels on _LibraryViewState {
  Widget _row(
    IconData icon,
    String name,
    int count,
    bool selected,
    VoidCallback open, {
    Widget? menu,
  }) {
    final color = selected ? _gold : _ink;
    return Material(
      color: selected ? _warm : Colors.transparent,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () {
          _keys.requestFocus();
          open();
        },
        child: Padding(
          padding: EdgeInsets.only(left: 12, right: menu == null ? 12 : 0),
          child: SizedBox(
            height: 35,
            child: Row(
              children: [
                Icon(icon, size: 16, color: selected ? _gold : _muted),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _text(
                      13,
                      color,
                      selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Text('$count', style: _text(11.5, selected ? _gold : _muted)),
                ?menu,
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(String title, {Widget? action}) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 11, 0, 4),
    child: SizedBox(
      height: 32,
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: FittedBox(fit: BoxFit.scaleDown, child: _label(title)),
            ),
          ),
          ?action,
        ],
      ),
    ),
  );

  Widget _sidebar() {
    final albums = c.albums.entries.toList()
      ..sort((a, b) => a.value.toLowerCase().compareTo(b.value.toLowerCase()));
    final tags = c.tagCounts.entries.toList();
    final searches = c.searches.toList()..sort();
    return Container(
      decoration: const BoxDecoration(
        color: _panel,
        border: Border(right: BorderSide(color: _line)),
      ),
      child: CustomScrollView(
        primary: false,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 15),
            sliver: SliverList.list(
              children: [
                _header(
                  'Library',
                  action: _button(
                    LucideIcons.chevronsRight,
                    'Auto-advance after rating or flag   A',
                    c.toggleAdvance,
                    active: c.advance,
                  ),
                ),
                for (final section in LibrarySection.values)
                  _row(
                    switch (section) {
                      LibrarySection.all => LucideIcons.images,
                      LibrarySection.recent => LucideIcons.history,
                      LibrarySection.picks => LucideIcons.flag,
                      LibrarySection.rejected => LucideIcons.ban,
                      LibrarySection.edited => LucideIcons.slidersHorizontal,
                      LibrarySection.unrated => LucideIcons.star,
                    },
                    section.label,
                    c.count(section),
                    c.section == section && c.album == null && c.tag == null,
                    () => c.browse(section: section),
                  ),
              ],
            ),
          ),
          const SliverToBoxAdapter(child: _rule),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
            sliver: SliverList.builder(
              itemCount: searches.length + 1,
              itemBuilder: (_, i) {
                if (i == 0) {
                  return _header(
                    'Smart views',
                    action: _button(
                      LucideIcons.plus,
                      'Save current filters and sort',
                      () async {
                        final name = await _askName(
                          title: 'Save smart view',
                          label: 'View name',
                          action: 'Save',
                          search: true,
                        );
                        if (mounted && name != null) c.saveSearch(name);
                      },
                    ),
                  );
                }
                final key = searches[i - 1];
                return Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: _button(LucideIcons.bookmark, key, () {
                          if (!c.recallSearch(key)) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'This view references a deleted album.',
                                ),
                              ),
                            );
                          }
                          _keys.requestFocus();
                        }, text: key),
                      ),
                    ),
                    _button(
                      LucideIcons.x,
                      'Forget $key',
                      () => c.forgetSearch(key),
                      size: 13,
                    ),
                  ],
                );
              },
            ),
          ),
          const SliverToBoxAdapter(child: _rule),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 14),
            sliver: SliverList.builder(
              itemCount: albums.isEmpty ? 2 : albums.length + 1,
              itemBuilder: (_, index) {
                if (index == 0) {
                  return _header(
                    'Albums',
                    action: _button(
                      LucideIcons.plus,
                      'New album',
                      () => _album(),
                    ),
                  );
                }
                if (albums.isEmpty) {
                  return Align(
                    alignment: Alignment.centerLeft,
                    child: _button(
                      LucideIcons.album,
                      'Create an album',
                      () => _album(),
                      text: 'Create album',
                    ),
                  );
                }
                final album = albums[index - 1];
                final id = album.key;
                return _row(
                  LucideIcons.album,
                  album.value,
                  c.albumSize(id),
                  c.album == id,
                  () => c.browse(album: id),
                  menu: _menu<String>(
                    label: 'Manage ${album.value}',
                    icon: LucideIcons.ellipsis,
                    width: 26,
                    items: () => [
                      if (c.current != null)
                        _item(
                          'add',
                          'Add selected photos',
                          icon: LucideIcons.plus,
                        ),
                      _item('rename', 'Rename', icon: LucideIcons.pencil),
                      _item(
                        'delete',
                        'Delete album…',
                        icon: LucideIcons.trash2,
                        destructive: true,
                      ),
                    ],
                    select: (action) {
                      switch (action) {
                        case 'add':
                          c.setMembership(id, _ids);
                        case 'rename':
                          _album(rename: id);
                        case 'delete':
                          _remove(album: id);
                      }
                    },
                  ),
                );
              },
            ),
          ),
          const SliverToBoxAdapter(child: _rule),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 20),
            sliver: SliverList.builder(
              itemCount: tags.isEmpty ? 2 : tags.length + 1,
              itemBuilder: (_, index) {
                if (index == 0) {
                  return _header(
                    'Tags',
                    action: c.current == null
                        ? null
                        : _button(LucideIcons.plus, 'Tag selection', _tag),
                  );
                }
                if (tags.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(12, 5, 8, 10),
                    child: Text('No tags yet', style: _text(12, _muted)),
                  );
                }
                final tag = tags[index - 1];
                return _row(
                  LucideIcons.tag,
                  tag.key,
                  tag.value,
                  c.tag == tag.key,
                  () => c.browse(tag: tag.key),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _fact(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 68, child: Text(label, style: _text(12, _muted))),
        Expanded(
          child: Tooltip(
            message: value,
            child: Text(
              value,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: _text(12),
            ),
          ),
        ),
      ],
    ),
  );

  // Preserve the search field's position when a query has no results.
  Widget _inspectorPlaceholder() => Container(
    decoration: const BoxDecoration(
      color: _panel,
      border: Border(left: BorderSide(color: _line)),
    ),
    alignment: Alignment.center,
    child: Text('No photo selected', style: _text(13, _muted)),
  );

  Widget _inspector(Photo photo) {
    final meta = photo.metadata;
    final ext = p.extension(photo.path).replaceFirst('.', '').toUpperCase();
    final facts = <String, String>{
      if (meta['width'] != null && meta['height'] != null)
        'Original': '${meta['width']} × ${meta['height']}',
      if (ext.isNotEmpty) 'Format': ext,
      if (meta['taken'] != null)
        'Captured': '${meta['taken']}'.replaceFirst('T', ' '),
      if (meta['camera'] != null) 'Camera': '${meta['camera']}',
      if (meta['lens'] != null) 'Lens': '${meta['lens']}',
      if (meta['aperture'] != null) 'Aperture': '${meta['aperture']}',
      if (meta['shutter'] != null) 'Shutter': '${meta['shutter']}',
      if (meta['iso'] != null) 'ISO': '${meta['iso']}',
      'Folder': p.basename(p.dirname(photo.path)),
      if (meta['color'] != null) 'Color': '${meta['color']}',
      'Identity': photo.digest == null ? 'Not recorded' : 'SHA-256 saved',
    };
    return Container(
      decoration: const BoxDecoration(
        color: _panel,
        border: Border(left: BorderSide(color: _line)),
      ),
      child: Column(
        children: [
          Expanded(
            child: ListView(
              primary: false,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
              children: [
                SizedBox(
                  height: 52,
                  child: Row(
                    children: [
                      _label('Photo info'),
                      const Spacer(),
                      _button(
                        LucideIcons.x,
                        'Close photo info',
                        () => c.setLayout(showInfo: false),
                      ),
                    ],
                  ),
                ),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: AspectRatio(
                    aspectRatio: 1.5,
                    child: ColoredBox(
                      color: _back,
                      child: _thumbnail(photo, fit: true),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Tooltip(
                  message: photo.path,
                  child: Text(
                    photo.name,
                    style: _text(13, _ink, FontWeight.w600),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(height: 10),
                for (final entry in facts.entries)
                  _fact(entry.key, entry.value),
                const SizedBox(height: 14),
                _rule,
                const SizedBox(height: 9),
                Row(
                  children: [
                    _label('Tags'),
                    const Spacer(),
                    _button(LucideIcons.plus, 'Add tag to selection', _tag),
                  ],
                ),
                if (photo.tags.isEmpty)
                  Text('No tags', style: _text(12, _muted)),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final tag in photo.tags)
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          color: _line,
                        ),
                        padding: const EdgeInsets.only(left: 9),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                tag,
                                overflow: TextOverflow.ellipsis,
                                style: _text(12),
                              ),
                            ),
                            _button(
                              LucideIcons.x,
                              'Remove $tag from this photo',
                              () => c.tagMany([photo.id], tag, remove: true),
                              size: 12,
                              width: 27,
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: _rule,
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: SizedBox(
              width: double.infinity,
              height: 35,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _gold,
                  side: const BorderSide(color: Color(0xff65513a)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                onPressed: widget.onOpen,
                icon: const Icon(LucideIcons.slidersHorizontal, size: 15),
                label: Text(
                  'Open in Develop',
                  style: _text(13, _gold, FontWeight.w600),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
