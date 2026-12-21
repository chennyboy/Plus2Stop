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
    final color = selected ? _ink : _muted;

    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Semantics(
        selected: selected,
        button: true,
        child: _focusFrame(
          Material(
            color: selected ? _selected : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () {
                _keys.requestFocus();
                open();
              },
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.only(right: 16),
                child: Row(
                  children: [
                    Container(
                      height: 26,
                      width: 3,
                      decoration: BoxDecoration(
                        color: selected ? _accent : Colors.transparent,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Icon(icon, size: 19, color: selected ? _accent : _muted),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Tooltip(
                        message: name,
                        excludeFromSemantics: true,
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _text(
                            14,
                            color,
                            selected ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                      ),
                    ),
                    ?menu,
                    const SizedBox(width: 5),
                    Text('$count', style: _text(13, color, FontWeight.w500)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(String title, {Key? key, Widget? action}) =>
      SliverToBoxAdapter(
        child: Container(
          key: key,
          alignment: Alignment.center,
          constraints: const BoxConstraints(minHeight: 52),
          margin: const EdgeInsets.fromLTRB(24, 0, 12, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(title, style: _text(14, _ink, FontWeight.w600)),
              ),
              ?action,
            ],
          ),
        ),
      );

  static const _division = SliverToBoxAdapter(
    child: Padding(padding: EdgeInsets.symmetric(horizontal: 24), child: _rule),
  );

  Widget _sidebar() {
    final albums = c.albums.entries.toList()
      ..sort((a, b) => a.value.toLowerCase().compareTo(b.value.toLowerCase()));
    final tags = c.tagCounts.entries.toList();
    final searches = c.searches.toList()..sort();
    return Container(
      decoration: const BoxDecoration(
        color: _collectionsBackground,
        border: Border(right: BorderSide(color: _line)),
      ),
      child: Column(
        children: [
          Container(
            height: _headerHeight,
            padding: const EdgeInsets.only(left: 24, right: 12),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: _line)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Library',
                    style: _text(16, _ink, FontWeight.bold),
                  ),
                ),
                _button(
                  LucideIcons.panelLeft,
                  'Hide collections',
                  () => _showSidebar(false),
                ),
              ],
            ),
          ),
          Expanded(
            child: CustomScrollView(
              controller: _collections,
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                  sliver: SliverList.list(
                    children: [
                      for (final section in LibrarySection.values)
                        _row(
                          switch (section) {
                            LibrarySection.all => LucideIcons.images,
                            LibrarySection.recent => LucideIcons.history,
                            LibrarySection.picks => LucideIcons.flag,
                            LibrarySection.rejected => LucideIcons.flagOff,
                            LibrarySection.edited =>
                              LucideIcons.slidersHorizontal,
                            LibrarySection.unrated => LucideIcons.star,
                          },
                          section.label,
                          c.count(section),
                          c.section == section &&
                              c.album == null &&
                              c.tag == null,
                          () => c.browse(section: section),
                        ),
                    ],
                  ),
                ),
                _division,
                _header(
                  'Albums',
                  key: _albumsHeading,
                  action: _button(
                    LucideIcons.plus,
                    'New album',
                    () => _album(),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                  sliver: SliverList.builder(
                    itemCount: albums.isEmpty ? 1 : albums.length,
                    itemBuilder: (_, index) {
                      if (albums.isEmpty) {
                        return _button(
                          LucideIcons.album,
                          'Create an album',
                          () => _album(),
                          text: 'Create album',
                        );
                      }
                      final album = albums[index];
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
                _division,
                _header(
                  'Saved searches',
                  action: _button(
                    LucideIcons.plus,
                    'Save current filters and sort',
                    () async {
                      final name = await _askName(
                        title: 'Save current search',
                        label: 'Search name',
                        action: 'Save',
                        search: true,
                      );
                      if (mounted && name != null) c.saveSearch(name);
                    },
                  ),
                ),
                if (searches.isNotEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                    sliver: SliverList.builder(
                      itemCount: searches.length,
                      itemBuilder: (_, i) {
                        final key = searches[i];
                        return Row(
                          children: [
                            Expanded(
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: _button(LucideIcons.search, key, () {
                                  if (!c.recallSearch(key)) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'This search references a deleted album.',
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
                              size: 17,
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                _division,
                _header(
                  'Tags',
                  key: _tagsHeading,
                  action: c.current == null
                      ? null
                      : _button(LucideIcons.plus, 'Tag selection', _tag),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                  sliver: SliverList.builder(
                    itemCount: tags.isEmpty ? 1 : tags.length,
                    itemBuilder: (_, index) {
                      if (tags.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(12, 5, 8, 10),
                          child: Text('No tags yet', style: _text(13, _muted)),
                        );
                      }
                      final tag = tags[index];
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
          ),
        ],
      ),
    );
  }

  Widget _facts(Map<String, String> values) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Column(
      children: [
        for (final entry in values.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 96,
                  child: Text(entry.key, style: _text(13, _muted)),
                ),
                Expanded(
                  child: Tooltip(
                    message: entry.value,
                    child: Text(
                      entry.value,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: _text(13),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );

  Widget _infoHeader() => SizedBox(
    height: _headerHeight - 1,
    child: Row(
      children: [
        Expanded(
          child: Text('Photo info', style: _text(16, _ink, FontWeight.w600)),
        ),
        _button(LucideIcons.x, 'Close photo info', () => _showInfo(false)),
      ],
    ),
  );

  // Preserve the search field's position when a query has no results.
  Widget _inspector(Photo? photo) => Container(
    decoration: const BoxDecoration(
      color: _panel,
      border: Border(left: BorderSide(color: _line)),
    ),
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 16, right: 8),
          child: _infoHeader(),
        ),
        _rule,
        if (photo == null)
          Expanded(
            child: Center(
              child: Text('No photo selected', style: _text(14, _muted)),
            ),
          )
        else ...[
          Expanded(child: _details(photo)),
          _rule,
          Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              width: double.infinity,
              height: 46,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  backgroundColor: studio.raised,
                  foregroundColor: _ink,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  side: const BorderSide(color: _line),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
                onPressed: widget.onEdit ?? widget.onOpen,
                icon: const Icon(LucideIcons.slidersHorizontal, size: 18),
                label: Text(
                  widget.onEdit == null ? 'Open in Develop' : 'Edit photo',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _text(14, _ink, FontWeight.w600),
                ),
              ),
            ),
          ),
        ],
      ],
    ),
  );

  Widget _details(Photo photo) {
    final meta = photo.metadata;
    final ext = p.extension(photo.path).replaceFirst('.', '').toUpperCase();
    final exposure = <String, String>{
      if (meta['aperture'] != null) 'Aperture': 'ƒ/${meta['aperture']}',
      if (meta['shutter'] != null) 'Shutter': '${meta['shutter']} s',
      if (meta['iso'] != null) 'ISO': '${meta['iso']}',
    };
    final camera = <String, String>{
      if (meta['camera'] != null) 'Camera': '${meta['camera']}',
      if (meta['lens'] != null) 'Lens': '${meta['lens']}',
      if (meta['taken'] != null)
        'Captured': '${meta['taken']}'.replaceFirst('T', ' '),
    };
    return ListView(
      primary: false,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
      children: [
        AspectRatio(
          aspectRatio: 1.5,
          child: ColoredBox(
            color: studio.canvasMatte,
            child: _thumbnail(photo, fit: true),
          ),
        ),
        const SizedBox(height: 12),
        Tooltip(
          message: photo.path,
          child: Text(
            photo.name,
            style: _text(14, _ink, FontWeight.w600),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          [
            if (ext.isNotEmpty) ext,
            if (meta['width'] != null && meta['height'] != null)
              '${meta['width']} × ${meta['height']}',
          ].join('   ·   '),
          style: _text(13, _muted),
        ),
        const SizedBox(height: 16),
        if (exposure.isNotEmpty) ...[
          if (MediaQuery.textScalerOf(context).scale(15) > 18)
            _facts(exposure)
          else
            Row(
              children: [
                for (final entry in exposure.entries)
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(entry.key, style: _text(12, _muted)),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            entry.value,
                            style: _text(14, _ink, FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 16),
        ],
        _rule,
        if (camera.isNotEmpty) ...[_facts(camera), _rule],
        _facts({
          'Folder': p.basename(p.dirname(photo.path)),
          if (meta['color'] != null) 'Color': '${meta['color']}',
          'Identity': photo.digest == null ? 'Not recorded' : 'SHA-256 saved',
        }),
        _rule,
        const SizedBox(height: 8),
        Row(
          children: [
            Text('Tags', style: _text(14, _ink, FontWeight.w600)),
            const Spacer(),
            _button(LucideIcons.plus, 'Add tag to selection', _tag),
          ],
        ),
        if (photo.tags.isEmpty) Text('No tags', style: _text(13, _muted)),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final tag in photo.tags)
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  color: studio.raised,
                ),
                padding: const EdgeInsets.only(left: 9),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        tag,
                        overflow: TextOverflow.ellipsis,
                        style: _text(13),
                      ),
                    ),
                    _button(
                      LucideIcons.x,
                      'Remove $tag from this photo',
                      () => c.tagMany([photo.id], tag, remove: true),
                      size: 16,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}
