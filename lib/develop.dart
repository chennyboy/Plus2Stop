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
                      border: Border.all(color: accent, width: 1.5),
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
    if (name == 'Looks' && preview.error != null) return;
    final opening = drawer != name;
    _commitDraft();
    if (_candidate != null) _tryLook(null);
    if (opening) {
      _tool('');
      if (name == 'Looks') preview.timeLook('proof');
    }
    drawer = opening ? name : '';
    _rebuild();
  }

  Widget _viewRail(bool stripVisible) {
    final loaded = preview.image != null && preview.error == null;
    final compact = MediaQuery.sizeOf(context).height < 700;
    return Material(
      color: toolRail,
      child: SizedBox(
        width: 60,
        child: Column(
          children: [
            const SizedBox(height: 16),
            railButton(LucideIcons.columns2, 'Compare photos   Q', _survey),
            const Spacer(),
            railButton(
              LucideIcons.plus,
              'Zoom in',
              !loaded || viewport.zoom >= viewport.ceiling
                  ? null
                  : () => viewport.setZoom(viewport.zoom * 1.4),
            ),
            const SizedBox(height: 2),
            railButton(
              LucideIcons.scan,
              'Fit   F',
              loaded ? viewport.fit : null,
            ),
            const SizedBox(height: 2),
            railButton(
              LucideIcons.minus,
              'Zoom out',
              !loaded || viewport.zoom <= 1
                  ? null
                  : () => viewport.setZoom(viewport.zoom / 1.4),
            ),
            Divider(indent: 13, endIndent: 13, height: stripVisible ? 52 : 26),
            Semantics(
              toggled: stripVisible,
              child: railButton(
                LucideIcons.panelBottom,
                stripVisible ? 'Hide filmstrip' : 'Show filmstrip',
                () {
                  film = !stripVisible;
                  _rebuild();
                },
              ),
            ),
            SizedBox(height: stripVisible ? (compact ? 17 : 27) : 14),
          ],
        ),
      ),
    );
  }

  Widget _toolMenu() {
    PopupMenuItem<VoidCallback> entry(
      IconData icon,
      String label,
      VoidCallback? run, {
      bool? checked,
    }) => PopupMenuItem<VoidCallback>(
      value: run,
      enabled: run != null,
      child: Semantics(
        checked: checked,
        child: Row(
          children: [
            Icon(icon, size: 19, color: run == null ? dust : ink),
            const SizedBox(width: 12),
            Expanded(child: Text(shortcut(label))),
            if (checked == true) ...[
              gap,
              const Icon(LucideIcons.check, size: 18, color: accent),
            ],
          ],
        ),
      ),
    );
    return PopupMenuButton<VoidCallback>(
      tooltip: 'More editing tools',
      icon: const Icon(LucideIcons.ellipsis, size: 22, color: ink),
      constraints: const BoxConstraints(minWidth: 300, maxWidth: 354),
      onSelected: (run) => run(),
      itemBuilder: (_) => [
        entry(
          LucideIcons.pipette,
          'Sample neutral gray   W',
          preview.error == null ? _pick : null,
          checked: picking,
        ),
        entry(
          LucideIcons.triangleAlert,
          'Output clipping   J',
          preview.error == null ? _warn : null,
          checked: warnings,
        ),
        entry(
          LucideIcons.chevronsRight,
          'Auto-advance   A',
          catalog.toggleAdvance,
          checked: catalog.advance,
        ),
        const PopupMenuDivider(),
        entry(LucideIcons.copy, 'Copy look   Ctrl+C', _copy),
        entry(
          LucideIcons.clipboardPaste,
          'Paste look   Ctrl+V',
          copied == null ? null : _paste,
        ),
        entry(
          LucideIcons.listChecks,
          'Paste settings   Ctrl+Shift+V',
          copied == null ? null : () => _paste(selective: true),
        ),
        const PopupMenuDivider(),
        entry(
          LucideIcons.fileText,
          'Portable edits   Ctrl+S',
          exchanging ? null : _exchange,
        ),
      ],
    );
  }

  Widget _toolRail() {
    final available = preview.error == null;
    final editing = tool == 'edit' && drawer.isEmpty && available;
    Widget toggle(String id, IconData icon, String hint) {
      final active = drawer.isEmpty && tool == id;
      return railButton(
        icon,
        hint,
        available ? () => _tool(active ? '' : id) : null,
        selected: active && available,
      );
    }

    return Material(
      color: toolRail,
      child: SizedBox(
        width: 60,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                primary: false,
                padding: const EdgeInsets.only(top: 16),
                child: Column(
                  children: [
                    railButton(
                      LucideIcons.swatchBook,
                      'Looks   L',
                      available ? () => _toggle('Looks') : null,
                      selected: drawer == 'Looks' && available,
                    ),
                    const SizedBox(height: 7),
                    Semantics(
                      label: 'Edit   E',
                      child: toggle(
                        'edit',
                        LucideIcons.slidersHorizontal,
                        editing ? 'Hide inspector' : 'Show inspector',
                      ),
                    ),
                    const SizedBox(height: 7),
                    toggle('crop', LucideIcons.crop, 'Crop   C'),
                    const SizedBox(height: 7),
                    toggle('mask', LucideIcons.circleDashed, 'Masks   M'),
                    const Divider(height: 32, indent: 13, endIndent: 13),
                    railButton(
                      LucideIcons.history,
                      'History   H',
                      () => _toggle('History'),
                      selected: drawer == 'History',
                    ),
                    const SizedBox(height: 7),
                    railButton(
                      LucideIcons.layers,
                      'Versions',
                      () => _toggle('Versions'),
                      selected: drawer == 'Versions',
                    ),
                    const SizedBox(height: 7),
                    SizedBox.square(dimension: 44, child: _toolMenu()),
                  ],
                ),
              ),
            ),
            railButton(LucideIcons.tag, 'Add tag', _addTag),
            const SizedBox(height: 8),
            railButton(
              LucideIcons.info,
              'Photo info',
              () => _toggle('Info'),
              selected: drawer == 'Info',
            ),
            const SizedBox(height: 27),
          ],
        ),
      ),
    );
  }

  Future<void> _addTag() async {
    final item = photo!;
    final tag = await nameDialog(context, 'Add tag', item.tags.toSet());
    if (!mounted || tag == null || catalog.byId(item.id) == null) return;
    catalog.tagMany([item.id], tag);
    _snack('Added tag “$tag”');
  }

  Widget _tags(Photo item) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(child: Text('Tags', style: text)),
            action(LucideIcons.plus, 'Tag this photo', _addTag),
          ],
        ),
        if (item.tags.isEmpty)
          const Text('No tags yet', style: small)
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final tag in item.tags)
                InputChip(
                  label: Text(tag, overflow: TextOverflow.ellipsis),
                  deleteIcon: const Icon(LucideIcons.x, size: 16),
                  deleteButtonTooltipMessage: 'Remove tag $tag',
                  onDeleted: () =>
                      catalog.tagMany([item.id], tag, remove: true),
                ),
            ],
          ),
      ],
    ),
  );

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
    final entries = drawer == 'Versions'
        ? book.versions(item.id)
        : const <Checkpoint>[];
    final h = history!;
    Widget tile(
      String label,
      IconData icon,
      VoidCallback tap, {
      bool selected = false,
      VoidCallback? remove,
      String? value,
    }) => ListTile(
      minLeadingWidth: 20,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: Icon(icon, size: 19, color: selected ? accent : dust),
      title: Text(
        label,
        style: text.copyWith(color: selected ? ink : dust),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: tap,
      selected: selected,
      selectedTileColor: selectedSurface,
      trailing: remove != null
          ? action(LucideIcons.trash2, 'Delete $label', remove)
          : value == null
          ? null
          : Text(
              value,
              style: text.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
    );
    return Material(
      color: panel,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 16, 12, 16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    drawer == 'Info' ? 'Photo info' : drawer,
                    style: text.copyWith(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                action(LucideIcons.x, 'Hide panel', () => _toggle(drawer)),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              key: PageStorageKey('photo-$drawer'),
              primary: false,
              padding: const EdgeInsets.symmetric(vertical: 10),
              children: [
                if (drawer == 'Info') ...[
                  _infoBlock(LucideIcons.fileImage, 'File', {
                    'Name': item.name,
                    'Dimensions':
                        '${item.metadata['width']} × ${item.metadata['height']}',
                    'Profile': item.metadata['color'],
                    'Folder': p.dirname(item.path),
                  }),
                  const Divider(height: 24),
                  _infoBlock(LucideIcons.camera, 'Capture', {
                    'Camera': item.metadata['camera'],
                    'Lens': item.metadata['lens'],
                    'Captured': item.metadata['taken']?.toString().replaceFirst(
                      'T',
                      ' ',
                    ),
                    'Aperture': item.metadata['aperture'] == null
                        ? null
                        : 'ƒ/${item.metadata['aperture']}',
                    'Shutter': item.metadata['shutter'] == null
                        ? null
                        : '${item.metadata['shutter']} s',
                    'ISO': item.metadata['iso'],
                  }),
                  const Divider(height: 24),
                  _tags(item),
                ] else if (drawer == 'History') ...[
                  for (int i = h.entries.length - 1; i >= 0; i--)
                    tile(
                      h.entries[i].name,
                      h.index == i ? LucideIcons.check : LucideIcons.clock,
                      () => _restore(i),
                      selected: h.index == i,
                      value: _historyValue(h.entries[i]),
                    ),
                ] else ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 8,
                    ),
                    child: action(
                      LucideIcons.plus,
                      'Save all edits',
                      () => _name(false),
                      label: 'Save version',
                      filled: true,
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
                              if (catalog.byId(id) == null ||
                                  book
                                      .versions(id)
                                      .any(
                                        (v) =>
                                            v.name.toLowerCase() ==
                                            entry.name.toLowerCase(),
                                      )) {
                                return;
                              }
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
    );
  }

  String? _historyValue(Checkpoint step) {
    final key = step.name.toLowerCase();
    final amount = step.recipe[key];
    if (amount is! num) return null;
    final digits = key == 'exposure' || key == 'angle' ? 2 : 0;
    return '${amount > 0 ? '+' : ''}${amount.toStringAsFixed(digits)}';
  }

  Widget _infoBlock(IconData icon, String title, Map<String, Object?> values) {
    final fields = values.entries.where(
      (e) => e.value != null && e.value != '',
    );
    final stack = MediaQuery.textScalerOf(context).scale(15) >= 22;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Row(
              children: [
                Icon(icon, size: 18, color: dust),
                gap,
                Expanded(
                  child: Text(
                    title,
                    style: text.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          if (fields.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Text('No capture data available', style: small),
            ),
          for (final entry in fields) ...[
            const SizedBox(height: 16),
            if (stack || entry.key == 'Folder' || entry.key == 'Name') ...[
              Text(entry.key, style: small),
              const SizedBox(height: 4),
              SelectableText(
                '${entry.value}',
                style: text.copyWith(height: 1.35),
              ),
            ] else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(entry.key, style: small),
                  gap,
                  Expanded(
                    child: SelectableText(
                      '${entry.value}',
                      textAlign: TextAlign.right,
                      style: text.copyWith(fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
          ],
        ],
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
                    const Icon(LucideIcons.imageOff, color: accent, size: 32),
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

  Widget _zoomMenu(bool allowActual, bool compact) {
    final loaded = preview.image != null && preview.error == null;
    final current = viewport.zoom == 1 ? 'Fit' : '${viewport.percent.round()}%';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: PopupMenuButton<int>(
            tooltip: 'Zoom level',
            enabled: loaded,
            onSelected: (value) {
              if (value == 0) {
                viewport.fit();
              } else {
                viewport.setZoom(viewport.actual * value / 100);
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 0, child: Text('Fit   F')),
              for (final percent in [25, 50, 100, 200, 400])
                if (viewport.actual * percent >= 100)
                  PopupMenuItem(value: percent, child: Text('$percent%')),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: SizedBox(
                height: 44,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        current,
                        style: text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (!compact || current == 'Fit') ...[
                      const SizedBox(width: 4),
                      const Icon(
                        LucideIcons.chevronDown,
                        size: 16,
                        color: dust,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        if (allowActual)
          Tooltip(
            message: 'Actual pixels   Z',
            child: TextButton(
              onPressed: loaded
                  ? () => viewport.setZoom(viewport.actual)
                  : null,
              child: Text(
                '100%',
                style: small.copyWith(color: current == '100%' ? ink : dust),
              ),
            ),
          ),
      ],
    );
  }

  Widget _imageFooter(Photo item) {
    final position = catalog.position(item.id) + 1;
    final length = catalog.visible.length;
    final tally = '$position / $length';
    final flag = switch (item.flag) {
      1 => 'Picked',
      -1 => 'Rejected',
      _ => 'Unflagged',
    };
    final status = Semantics(
      liveRegion: true,
      label:
          '${item.name}, photo $position of $length, $flag, ${item.rating} of 5 stars',
      excludeSemantics: true,
      child: Tooltip(
        message: '${item.name}   ·   $tally',
        child: Text(
          tally,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: text.copyWith(
            fontWeight: FontWeight.w500,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final size = MediaQuery.textScalerOf(context).scale(15);
        // A second row keeps long counts and zoom labels readable at large text sizes.
        final split =
            box.maxWidth < 330 + math.max(126, tally.length * size * 1.3);
        final showActual = box.maxWidth >= 365 + 15 * size;
        final rating = RatingBar(
          photo: item,
          compact: box.maxWidth < 334,
          rate: (stars) {
            _commitDraft();
            catalog.cull([item.id], stars: stars);
          },
          flag: (flag) {
            _commitDraft();
            catalog.cull([item.id], flag: flag);
          },
        );
        return Padding(
          padding: EdgeInsets.symmetric(
            horizontal: box.maxWidth < 600 ? 10 : 20,
            vertical: split ? 2 : 7,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (split) rating,
              Row(
                children: [
                  Expanded(child: status),
                  if (!split) rating,
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: _zoomMenu(
                        showActual,
                        box.maxWidth < 550 && !split,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _inspector(Photo item, Size size) => Inspector(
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
    onDone: () => _tool('edit'),
    onCancelCrop: _cancelCrop,
    onClose: () => _tool(''),
  );

  Widget _develop() {
    final item = photo!;
    final m = item.metadata;
    final size = Size(
      (m['width'] as num).toDouble(),
      (m['height'] as num).toDouble(),
    );
    final screen = MediaQuery.sizeOf(context);
    final textSize = MediaQuery.textScalerOf(context).scale(15);
    final showStrip = !zen && (film ?? (screen.height >= 700 && textSize < 22));
    final showDrawer =
        drawer.isNotEmpty && (drawer != 'Looks' || preview.error == null);
    final showTools = tool.isNotEmpty && preview.error == null;
    // Leave space for the canvas even when larger text widens the sheet.
    final panelWidth = math.min(
      (screen.width - 450).clamp(288.0, 496.0),
      340.0 + (textSize - 19).clamp(0.0, 13.0) * 12,
    );
    return Row(
      children: [
        if (!zen) _viewRail(showStrip),
        Expanded(
          child: Column(
            children: [
              Expanded(
                child: ColoredBox(
                  color: canvasMatte,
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
                                        Flexible(
                                          child: Text(
                                            'Loading original…',
                                            style: text,
                                          ),
                                        ),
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
                              (tool == 'edit' || tool.isEmpty))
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
                              child: Material(
                                color: Colors.black87,
                                borderRadius: BorderRadius.circular(8),
                                child: action(
                                  LucideIcons.minimize,
                                  'Show controls   Esc',
                                  () {
                                    zen = false;
                                    _rebuild();
                                  },
                                  color: ink,
                                ),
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
                                          : 'Red highlights   /   Blue shadows   ·   J to hide',
                                      style: small.copyWith(color: ink),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              if (!zen) Material(color: canvasMatte, child: _imageFooter(item)),
              if (showStrip)
                Filmstrip(
                  currentIndex: catalog.position(item.id),
                  photos: catalog.visible,
                  onOpen: _open,
                ),
            ],
          ),
        ),
        if (!zen && (showDrawer || showTools))
          SizedBox(
            width: panelWidth,
            child: showDrawer ? _drawer() : _inspector(item, size),
          ),
        if (!zen) _toolRail(),
      ],
    );
  }
}
