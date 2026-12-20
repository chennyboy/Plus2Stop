part of 'main.dart';

class _NavigatorMap extends StatelessWidget {
  const _NavigatorMap({
    required this.preview,
    required this.frame,
    required this.visible,
    required this.size,
    required this.viewport,
  });
  final Preview preview;
  final Rect frame, visible;
  final Size size;
  final Viewport viewport;
  @override
  Widget build(BuildContext context) {
    final pixels = preview.native;
    final ratio = math.min(146 / pixels.width, 98 / pixels.height);
    final map = pixels * ratio;
    void pan(Offset point) {
      final target = Offset(
        (.5 - point.dx / map.width) * frame.width,
        (.5 - point.dy / map.height) * frame.height,
      );
      viewport.move(target - viewport.pan, frame.size, size);
    }

    return MouseRegion(
      cursor: SystemMouseCursors.move,
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: Colors.white54),
          boxShadow: const [BoxShadow(blurRadius: 10, color: Colors.black54)],
        ),
        child: Listener(
          onPointerDown: (e) => pan(e.localPosition),
          onPointerMove: (e) => pan(e.localPosition),
          child: SizedBox.fromSize(
            size: map,
            child: Stack(
              fit: StackFit.expand,
              children: [
                RawImage(
                  image: preview.image,
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.medium,
                ),
                Positioned.fromRect(
                  rect: Rect.fromLTWH(
                    visible.left * ratio,
                    visible.top * ratio,
                    visible.width * ratio,
                    visible.height * ratio,
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: gold, width: 1.5),
                      color: Colors.white12,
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
}

extension _Darkroom on _StudioState {
  void _toggle(String name) {
    if (_candidate != null) _tryLook(null);
    if (name == 'Looks') {
      if (drawer != name) preview.timeLook('proof');
      _commitDraft();
      _tool('edit');
    }
    drawer = drawer == name ? '' : name;
    _rebuild();
  }

  Widget _rail() {
    return Container(
      width: 50,
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: const BoxDecoration(
        color: panel,
        border: Border(right: line),
      ),
      child: Column(
        children: [
          for (final item in [
            ('Looks', LucideIcons.wandSparkles),
            ('Versions', LucideIcons.layers),
            ('History', LucideIcons.history),
            ('Info', LucideIcons.info),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: action(
                item.$2,
                item.$1,
                () => _toggle(item.$1),
                active: drawer == item.$1,
                height: 36,
                size: 18,
              ),
            ),
          action(
            exchanging ? LucideIcons.clock : LucideIcons.fileJson,
            'Portable edits   Ctrl+S',
            exchanging ? null : _exchange,
            height: 36,
            size: 18,
          ),
          const SizedBox(height: 8),
          action(
            LucideIcons.pipette,
            'Sample neutral gray   W',
            _pick,
            active: picking,
            height: 36,
            size: 18,
          ),
          const SizedBox(height: 8),
          action(
            LucideIcons.triangleAlert,
            'Output clipping   J',
            _warn,
            active: warnings,
            height: 36,
            size: 18,
          ),
          const Spacer(),
          action(
            LucideIcons.copy,
            'Copy look   Ctrl+C',
            _copy,
            height: 36,
            size: 18,
          ),
          action(
            LucideIcons.clipboardPaste,
            'Paste look   Ctrl+V',
            copied == null ? null : _paste,
            height: 36,
            size: 18,
          ),
        ],
      ),
    );
  }

  Widget _drawer() {
    final item = photo!;
    if (drawer == 'Looks') {
      return LookBrowser(
        key: ValueKey(item.id),
        book: book,
        preview: preview,
        path: item.path,
        digest: item.digest,
        recipe: recipe,
        onPreview: _tryLook,
        onApply: (look) {
          book.used(look.id);
          _change(applyLook(recipe, look), true, look.name);
        },
        onAmount: (amount, done) =>
            _change(setAmount(recipe, amount), done, 'Look amount · $amount%'),
        onRemove: () => _change(removeLook(recipe), true, 'Remove look'),
        onSave: () => _name(true),
        onClose: () => _toggle('Looks'),
        onDelete: (look) {
          final saved = book.styles.firstWhere((e) => e.name == look.name);
          book.remove(null, look.name);
          _rebuild();
          _snack(
            'Removed ${look.name}',
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () {
                if (book.styles.any(
                  (e) => e.name.toLowerCase() == look.name.toLowerCase(),
                )) {
                  return;
                }
                book.save(null, look.name, saved.recipe);
                _rebuild();
              },
            ),
          );
        },
      );
    }
    final entries = book.versions(item.id);
    final h = history!;
    Widget tile(
      String label,
      IconData icon,
      VoidCallback tap, {
      bool selected = false,
      VoidCallback? remove,
    }) => ListTile(
      dense: true,
      minLeadingWidth: 18,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14),
      visualDensity: VisualDensity.compact,
      leading: Icon(icon, size: 15, color: selected ? gold : dust),
      title: Text(
        label,
        style: text.copyWith(color: selected ? gold : ink),
        overflow: TextOverflow.ellipsis,
      ),
      onTap: tap,
      selected: selected,
      selectedTileColor: gold.withValues(alpha: .08),
      trailing: remove == null
          ? null
          : action(LucideIcons.trash2, 'Delete $label', remove),
    );
    return Container(
      width: 212,
      decoration: const BoxDecoration(
        color: panel,
        border: Border(right: line),
      ),
      child: Material(
        color: Colors.transparent,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(15, 8, 6, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      drawer,
                      style: text.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                  action(LucideIcons.x, 'Hide panel', () => _toggle(drawer)),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 10),
                children: [
                  if (drawer == 'Info') ...[
                    for (final entry in {
                      'File': item.name,
                      'Folder': p.dirname(item.path),
                      ...item.metadata,
                    }.entries)
                      if (entry.value != null &&
                          entry.key != 'bytes' &&
                          entry.key != 'histogram')
                        Padding(
                          padding: const EdgeInsets.fromLTRB(15, 6, 15, 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                entry.key.toUpperCase(),
                                style: small.copyWith(
                                  fontSize: 10,
                                  letterSpacing: 1,
                                ),
                              ),
                              const SizedBox(height: 3),
                              SelectableText('${entry.value}', style: text),
                            ],
                          ),
                        ),
                  ] else if (drawer == 'History') ...[
                    for (int i = h.entries.length - 1; i >= 0; i--)
                      tile(
                        h.entries[i].name,
                        h.index == i ? LucideIcons.check : LucideIcons.clock,
                        () => _restore(i),
                        selected: h.index == i,
                      ),
                  ] else ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: action(
                        LucideIcons.plus,
                        'Save all edits',
                        () => _name(false),
                        label: 'Save version',
                      ),
                    ),
                    if (entries.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'Keep alternate edits of this photo, without duplicating the file.',
                          style: small,
                        ),
                      ),
                    for (final entry in entries)
                      tile(
                        entry.name,
                        LucideIcons.layers,
                        () => _change(entry.recipe, true, entry.name),
                        remove: () {
                          final id = item.id;
                          book.remove(id, entry.name);
                          _rebuild();
                          _snack(
                            'Removed ${entry.name}',
                            action: SnackBarAction(
                              label: 'Undo',
                              onPressed: () {
                                book.save(id, entry.name, entry.recipe);
                                _rebuild();
                              },
                            ),
                          );
                        },
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _unavailable(Photo item) {
    final problem = preview.error!;
    final legacy = item.digest == null;
    final changed = problem.contains('bytes differ');
    final offline = problem.contains('Cannot open original');
    final title = legacy
        ? 'Confirm the original'
        : changed
        ? 'The file has changed'
        : offline
        ? 'Original unavailable'
        : 'Preview unavailable';
    final help = legacy
        ? 'This older catalog has no fingerprint. In Catalog care, choose Check files, then review this photo at its original location.'
        : changed
        ? 'The file at this path is not the original. Locate an exact copy to reconnect your edits.'
        : offline
        ? 'Reconnect the drive and try again, or locate the moved file. Your edits and ratings are still in the catalog.'
        : problem;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 460),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: panel,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.file(
                File(item.thumbnail),
                height: 108,
                fit: BoxFit.contain,
                semanticLabel: 'Cached preview of ${item.name}',
                errorBuilder: (_, _, _) =>
                    const Icon(LucideIcons.imageOff, color: gold, size: 32),
              ),
              const SizedBox(height: 16),
              Semantics(
                header: true,
                liveRegion: true,
                child: Text(
                  title,
                  style: text.copyWith(
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                help,
                style: text.copyWith(height: 1.5),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              SelectableText(
                item.path,
                style: small,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 10,
                runSpacing: 8,
                children: [
                  if (!legacy)
                    action(LucideIcons.refreshCw, 'Reload original', () {
                      preview.clear();
                      _render();
                      _rebuild();
                    }, label: 'Try again'),
                  if (legacy)
                    action(
                      LucideIcons.databaseBackup,
                      'Catalog care   F8',
                      _care,
                      label: 'Catalog care',
                      filled: true,
                    )
                  else if (offline || changed)
                    action(
                      LucideIcons.folderOpen,
                      'Locate a moved file',
                      _locate,
                      label: 'Locate original',
                      filled: true,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _develop() {
    final item = photo!;
    final h = history!;
    final m = item.metadata;
    final size = Size(
      (m['width'] as num).toDouble(),
      (m['height'] as num).toDouble(),
    );
    final screen = MediaQuery.sizeOf(context);
    final narrow = screen.width < 1150;
    return Row(
      children: [
        if (!zen) ...[_rail(), if (drawer.isNotEmpty) _drawer()],
        Expanded(
          child: Column(
            children: [
              if (!zen)
                Container(
                  height: 47,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: const BoxDecoration(border: Border(bottom: line)),
                  child: LayoutBuilder(
                    builder: (context, box) => Row(
                      children: [
                        action(
                          LucideIcons.chevronLeft,
                          'Previous photo   ←',
                          catalog.visible.first.id == item.id
                              ? null
                              : () => _next(-1),
                        ),
                        action(
                          LucideIcons.chevronRight,
                          'Next photo   →',
                          catalog.visible.last.id == item.id
                              ? null
                              : () => _next(1),
                        ),
                        gap,
                        Expanded(
                          child: Tooltip(
                            message: item.path,
                            child: Text(
                              item.name,
                              style: text.copyWith(fontWeight: FontWeight.w500),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        if (box.maxWidth > 510) ...[
                          gap,
                          Text('${m['width']} × ${m['height']}', style: small),
                          rule,
                        ],
                        action(
                          LucideIcons.undo2,
                          'Undo   Ctrl+Z',
                          h.canUndo ? () => _restore(h.index - 1) : null,
                        ),
                        action(
                          LucideIcons.redo2,
                          'Redo   Ctrl+Y',
                          h.canRedo ? () => _restore(h.index + 1) : null,
                        ),
                        rule,
                        action(
                          LucideIcons.columns2,
                          'Before / after   B',
                          _compare,
                          label: box.maxWidth > 720 ? 'Compare' : null,
                          active: compare,
                        ),
                        action(LucideIcons.maximize, 'Hide controls   Tab', () {
                          if (_candidate != null) _tryLook(null);
                          zen = true;
                          _rebuild();
                        }),
                      ],
                    ),
                  ),
                ),
              Expanded(
                child: ColoredBox(
                  color: const Color(0xff101113),
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final image = preview.error == null
                          ? preview.image
                          : null;
                      final pixels = preview.native;
                      final frame = image == null
                          ? Rect.zero
                          : viewport.layout(
                              box.biggest,
                              pixels,
                              MediaQuery.devicePixelRatioOf(context),
                            );
                      final visible = image == null
                          ? Rect.zero
                          : viewport.visible(box.biggest, pixels, frame);
                      final inspecting =
                          image != null &&
                          !visible.isEmpty &&
                          pixels.longestSide >
                              math.max(image.width, image.height) &&
                          frame.longestSide *
                                  MediaQuery.devicePixelRatioOf(context) >
                              math.max(image.width, image.height) &&
                          visible.width * visible.height <= 16000000;
                      preview.inspect(inspecting ? visible : null);
                      final ready =
                          preview.detail?.bounds.intersect(visible) == visible;
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          if (preview.error != null)
                            _unavailable(item)
                          else if (image == null)
                            Stack(
                              fit: StackFit.expand,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Image.file(
                                    File(item.thumbnail),
                                    fit: BoxFit.contain,
                                    opacity: const AlwaysStoppedAnimation(.72),
                                    errorBuilder: (_, _, _) =>
                                        const SizedBox.shrink(),
                                  ),
                                ),
                                Align(
                                  alignment: Alignment.bottomCenter,
                                  child: Container(
                                    margin: const EdgeInsets.all(26),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 9,
                                    ),
                                    decoration: BoxDecoration(
                                      color: panel,
                                      borderRadius: BorderRadius.circular(7),
                                      border: Border.all(color: border),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        SizedBox.square(
                                          dimension: 14,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        ),
                                        gap,
                                        Text('Loading original…', style: text),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            )
                          else
                            PhotoCanvas(
                              key: ValueKey(item.id),
                              image: image,
                              onNeutral: picking ? _neutral : null,
                              before: compare || peek ? preview.original : null,
                              peek: peek,
                              frame: frame,
                              detail: preview.detail,
                              native: pixels,
                              viewport: viewport,
                              tool: tool,
                              mask: mask,
                              recipe: recipe,
                              change: _change,
                              actualZoom: viewport.actual,
                            ),
                          if (image != null &&
                              viewport.zoom > 1 &&
                              !zen &&
                              tool == 'edit')
                            Positioned(
                              left: 14,
                              bottom: 14,
                              child: _NavigatorMap(
                                preview: preview,
                                frame: frame,
                                visible: visible,
                                size: box.biggest,
                                viewport: viewport,
                              ),
                            ),
                          if (inspecting && !ready && !preview.loading)
                            Positioned(
                              right: 14,
                              bottom: 14,
                              child: ColoredBox(
                                color: Colors.black54,
                                child: Padding(
                                  padding: const EdgeInsets.all(6),
                                  child: Text(
                                    preview.inspectionError == null
                                        ? 'Rendering detail…'
                                        : 'Detail unavailable',
                                    style: small,
                                  ),
                                ),
                              ),
                            ),
                          if (image != null &&
                              (compare || peek) &&
                              preview.original != null)
                            for (final before in [true, if (!peek) false])
                              Positioned(
                                top: 14,
                                left: before ? 14 : null,
                                right: before
                                    ? null
                                    : zen
                                    ? 54
                                    : 14,
                                child: IgnorePointer(
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(
                                        alpha: .62,
                                      ),
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    child: Text(
                                      before ? 'Before' : 'After',
                                      style: small.copyWith(
                                        color: ink,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          if (zen)
                            Positioned(
                              right: 12,
                              top: 12,
                              child: action(
                                LucideIcons.minimize,
                                'Show controls   Tab',
                                () {
                                  zen = false;
                                  _rebuild();
                                },
                              ),
                            ),
                          if (image != null && (picking || warnings && !peek))
                            Positioned(
                              bottom: 16,
                              left: 6,
                              right: 6,
                              child: IgnorePointer(
                                child: Center(
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: Colors.black87,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 7,
                                    ),
                                    child: Text(
                                      picking
                                          ? 'Click a neutral midtone   ·   Esc to cancel'
                                          : 'Output   ·   Red: highlights   /   Blue: shadows   ·   J',
                                      style: small.copyWith(color: ink),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (tool == 'crop' && !zen)
                            Positioned(
                              right: 14,
                              bottom: 14,
                              child: action(
                                LucideIcons.check,
                                'Apply crop',
                                () => _tool('edit'),
                                label: 'Done',
                                filled: true,
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              if (!zen)
                Container(
                  height: 46,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: const BoxDecoration(border: Border(top: line)),
                  child: LayoutBuilder(
                    builder: (context, box) => Row(
                      children: [
                        if (box.maxWidth > 465) ...[
                          action(
                            LucideIcons.flag,
                            'Pick   P',
                            () => catalog.cull([
                              item.id,
                            ], flag: item.flag == 1 ? 0 : 1),
                            active: item.flag == 1,
                          ),
                          action(
                            LucideIcons.x,
                            'Reject   X',
                            () => catalog.cull([
                              item.id,
                            ], flag: item.flag == -1 ? 0 : -1),
                            active: item.flag == -1,
                          ),
                          rule,
                        ],
                        if (box.maxWidth > 342)
                          for (int i = 1; i <= 5; i++)
                            action(
                              item.rating >= i
                                  ? Icons.star_rounded
                                  : Icons.star_outline_rounded,
                              'Rate $i',
                              () => catalog.cull([
                                item.id,
                              ], stars: item.rating == i ? 0 : i),
                              color: item.rating >= i ? gold : dust,
                              width: 23,
                              size: 18,
                            ),
                        const Spacer(),
                        if (box.maxWidth > 565)
                          action(
                            LucideIcons.chevronsRight,
                            'Auto-advance after rating or flag   A',
                            catalog.toggleAdvance,
                            active: catalog.advance,
                          ),
                        if (box.maxWidth > 720 && m['iso'] != null)
                          Text(
                            [
                              if (m['aperture'] != null) 'ƒ/${m['aperture']}',
                              if (m['shutter'] != null) '${m['shutter']} s',
                              'ISO ${m['iso']}',
                            ].join('    '),
                            style: small,
                          ),
                        const Spacer(),
                        if (box.maxWidth > 530)
                          action(
                            LucideIcons.scan,
                            viewport.zoom > 1 ? 'Fit   F' : 'Actual pixels   Z',
                            preview.image == null
                                ? null
                                : viewport.toggleActual,
                            label: viewport.zoom > 1 ? 'Fit' : '100%',
                            compact: true,
                          ),
                        action(
                          LucideIcons.minus,
                          'Zoom out',
                          viewport.zoom <= 1
                              ? null
                              : () => viewport.setZoom(viewport.zoom / 1.4),
                        ),
                        SizedBox(
                          width: 58,
                          child: TextButton(
                            onPressed: viewport.fit,
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                            ),
                            child: Text(
                              viewport.zoom == 1
                                  ? 'Fit'
                                  : '${viewport.percent.round()}%',
                              style: text,
                            ),
                          ),
                        ),
                        action(
                          LucideIcons.plus,
                          'Zoom in',
                          viewport.zoom >= viewport.ceiling
                              ? null
                              : () => viewport.setZoom(viewport.zoom * 1.4),
                        ),
                        rule,
                        action(LucideIcons.galleryHorizontal, 'Filmstrip', () {
                          film = !film;
                          _rebuild();
                        }, active: film),
                      ],
                    ),
                  ),
                ),
              if (!zen && film)
                Filmstrip(
                  current: item,
                  photos: catalog.visible,
                  onOpen: _open,
                ),
            ],
          ),
        ),
        if (!zen && preview.error == null)
          Container(
            width: narrow ? 292 : 328,
            decoration: const BoxDecoration(
              color: panel,
              border: Border(left: line),
            ),
            child: Column(
              children: [
                SizedBox(
                  height: 52,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      for (final entry in [
                        ('edit', 'Edit', LucideIcons.slidersHorizontal),
                        ('crop', 'Crop', LucideIcons.crop),
                        ('mask', 'Mask', LucideIcons.blend),
                      ])
                        Flexible(
                          child: action(
                            entry.$3,
                            entry.$2,
                            () => _tool(entry.$1),
                            label: entry.$2,
                            active: tool == entry.$1,
                            compact: narrow,
                          ),
                        ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: Inspector(
                    key: ValueKey(item.id),
                    imageSize: size,
                    raw: preview.sensor,
                    recipe: recipe,
                    histogram: preview.histogram,
                    onChange: _change,
                    tool: tool,
                    selectedMask: mask,
                    onSelectMask: (m) {
                      mask = m;
                      _rebuild();
                    },
                    onReset: () => _change({}, true, 'Reset all'),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
