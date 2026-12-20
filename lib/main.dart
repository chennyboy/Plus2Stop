import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide Viewport;
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;
import 'package:window_manager/window_manager.dart';
import 'backup.dart';
import 'care.dart';
import 'canvas.dart';
import 'chrome.dart';
import 'dialogs.dart';
import 'delivery.dart';
import 'delivery_panel.dart';
import 'edits.dart';
import 'engine.dart';
import 'inspector/inspector.dart';
import 'jobs.dart';
import 'library/library.dart';
import 'preview.dart';
import 'looks/catalog.dart' show LookDefinition, builtIns, myLooks;
import 'looks/browser.dart';
import 'sidecar.dart';
import 'sync.dart';
import 'survey.dart';
import 'exchange.dart';
part 'develop.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  await windowManager.ensureInitialized();
  const opts = WindowOptions(
    title: 'Plus2Stop',
    size: Size(1480, 940),
    minimumSize: Size(940, 630),
    center: true,
    titleBarStyle: TitleBarStyle.hidden,
    backgroundColor: base,
  );
  await windowManager.waitUntilReadyToShow(opts, () async {
    await windowManager.show();
    await windowManager.focus();
  });
  final root = Vault.defaultHome(Platform.environment);
  final vault = Vault(root);
  try {
    Directory(root).createSync(recursive: true);
    _lease = File(
      p.join(root, '.catalog.lock'),
    ).openSync(mode: FileMode.append);
    _lease.lockSync(FileLock.exclusive, 0, 1);
  } on FileSystemException {
    runApp(
      MaterialApp(
        theme: darkTheme(),
        home: Scaffold(
          body: AlertDialog(
            title: const Text('Catalog unavailable'),
            content: const Text(
              'Close other Plus2Stop windows using this catalog or check folder permissions.',
            ),
            actions: [
              TextButton(
                onPressed: windowManager.close,
                child: const Text('Close'),
              ),
            ],
          ),
        ),
      ),
    );
    return;
  }
  _mount(vault, args);
}

// Hold the OS lock across catalog switches, until the last store and worker close.
late final RandomAccessFile _lease;
void _mount(Vault vault, [List<String> args = const []]) {
  Widget home;
  Catalog? catalog;
  EditBook? book;
  try {
    if (args.contains('--recover')) throw StateError('Recovery requested');
    final root = vault.active;
    catalog = Catalog.open(p.join(root, 'library.sqlite'));
    book = EditBook.open(p.join(root, 'history.sqlite'));
    final queue = ExportQueue(book.db);
    home = Studio(
      opened: (catalog, book, queue),
      root: root,
      vault: vault,
      initial: args.where((a) => !a.startsWith('-')).toList(),
    );
  } catch (_) {
    catalog?.dispose();
    book?.dispose();
    unawaited(windowManager.setPreventClose(false));
    home = Scaffold(
      body: CatalogCare(
        vault: vault,
        switched: () => _mount(vault),
        close: windowManager.close,
      ),
    );
  }
  runApp(
    MaterialApp(
      key: UniqueKey(),
      debugShowCheckedModeBanner: false,
      title: 'Plus2Stop',
      theme: darkTheme(),
      home: home,
    ),
  );
}

class Studio extends StatefulWidget {
  final String root;
  final Vault? vault;
  final (Catalog, EditBook, ExportQueue)? opened;
  final List<String> initial;
  final String? engine;
  const Studio({
    super.key,
    required this.root,
    this.vault,
    this.opened,
    this.initial = const [],
    this.engine,
  });
  @override
  State<Studio> createState() => _StudioState();
}

class _StudioState extends State<Studio> with WindowListener {
  late final Catalog catalog =
      widget.opened?.$1 ?? Catalog.open(p.join(widget.root, 'library.sqlite'));
  late final EditBook book =
      widget.opened?.$2 ?? EditBook.open(p.join(widget.root, 'history.sqlite'));
  late final PhotoJobs jobs = PhotoJobs(
    catalog,
    Directory(p.join(widget.root, 'thumbnails')),
    engine: widget.engine,
  );
  late final Preview preview = Preview(executable: widget.engine);
  final viewport = Viewport();
  final keyboard = FocusNode(debugLabel: 'Photo studio');
  History? history;
  Recipe recipe = {};
  LookDefinition? _candidate;
  void _tryLook(LookDefinition? look) {
    if (!developing || closing || _candidate == look) return;
    _candidate = look;
    preview.timeLook(look == null ? null : 'canvas');
    preview.queue.invalidate();
    _render();
    _rebuild();
  }

  Recipe? copied;
  Photo? get photo => catalog.current;
  bool get developing => history != null && photo != null;
  bool compare = false, zen = false, film = true, dropping = false;
  String tool = 'edit', drawer = '';
  int mask = -1;
  late final exports =
      widget.opened?.$3 ?? ExportQueue(book.db, engine: widget.engine);
  bool closing = false, maintenance = false;
  Future<void> _care() async {
    if (maintenance ||
        busy ||
        closing ||
        exchanging ||
        exports.entries.any((job) => job.stage == Stage.rendering) ||
        exports.pending > 0 && !exports.paused) {
      _snack('Finish imports and pause exports before opening Catalog care.');
      return;
    }
    _commitDraft();
    final before = photo;
    final vault = widget.vault ?? Vault(widget.root);
    setState(() => maintenance = true);
    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => CatalogCare(
          vault: vault,
          catalog: catalog,
          jobs: jobs,
          book: book,
          close: () => Navigator.pop(ctx),
          switched: () => _mount(vault),
        ),
      );
    } finally {
      if (mounted) {
        if (developing &&
            (before?.digest != photo!.digest ||
                before?.path != photo!.path ||
                preview.error != null)) {
          _load(photo);
        }
        setState(() => maintenance = false);
      }
    }
  }

  Timer? refresh;
  bool get busy => jobs.progress.running;
  @override
  void initState() {
    super.initState();
    catalog.addListener(_onCatalog);
    if (!catalog.isEmpty) unawaited(jobs.repairPreviews());
    preview.addListener(_rebuild);
    viewport.addListener(_zoom);
    if (widget.engine == null) {
      windowManager.addListener(this);
      windowManager.setPreventClose(true);
    }
    if (widget.initial.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _import(widget.initial, open: widget.initial.length == 1);
      });
    }
  }

  void _traceClose(String phase) {
    if (Platform.environment.containsKey('PLUS2STOP_CLOSE_TRACE')) {
      stdout.writeln('${DateTime.now().millisecondsSinceEpoch},$phase');
    }
  }

  @override
  Future<void> onWindowClose() async {
    _traceClose('requested');
    if (closing) return;
    if (maintenance) {
      await Navigator.of(context).maybePop();
      return;
    }
    closing = true;
    // Alt+F4 doesn't tap outside a focused numeric editor. Commit that value
    // and any in-progress slider/canvas gesture before taking down its state.
    FocusManager.instance.primaryFocus?.unfocus();
    await Future<void>.value();
    if (!mounted) return;
    _commitDraft();
    final wasPaused = exports.paused;
    exports.pause(true);
    if (busy || exports.pending > 0 && !wasPaused) {
      if (widget.engine == null && await windowManager.isMinimized()) {
        await windowManager.restore();
      }
      if (!mounted) return;
      final message = busy
          ? 'Finish the current file and stop importing. Photos already imported will stay in your library.'
          : 'Finish the current export and pause the queue. You can resume remaining files after reopening.';
      final leave = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Close Plus2Stop?'),
          content: SizedBox(
            width: 420,
            child: Text(
              busy && exports.pending > 0
                  ? '$message Remaining exports will pause.'
                  : message,
              style: text,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep working'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Finish and close'),
            ),
          ],
        ),
      );
      if (leave != true || !mounted) {
        closing = false;
        if (mounted) exports.pause(wasPaused);
        return;
      }
    }
    if (busy || exports.rendering || _writing != null) {
      unawaited(
        showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) => const PopScope(
            canPop: false,
            child: AlertDialog(
              content: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  gap,
                  Text('Finishing files before closing…', style: text),
                ],
              ),
            ),
          ),
        ),
      );
    }
    _traceClose('draining');
    if (busy) jobs.progress.cancel();
    await Future.wait([jobs.progress.idle, exports.idle, ?_writing]);
    if (!mounted) return;
    // No reliance on another vsync or on disposal of a modal route. An
    // iconified window may not draw. Never interrupt a publishing worker.
    _traceClose('writes-done');
    final holdsLease = widget.engine == null;
    runApp(const SizedBox.shrink());
    _release();
    _traceClose('stores-closed');
    await ImageWorker.stopAll();
    _traceClose('workers-stopped');
    // Native engine teardown can outlive the window. A photographer can now
    // reopen the catalog safely without waiting for Windows to unload DLLs.
    if (holdsLease) {
      try {
        _lease.closeSync();
        _traceClose('catalog-released');
      } on FileSystemException {
        // Windows releases the lock at process exit even if close fails.
        _traceClose('lease-close-error');
      }
    }
    await windowManager.setPreventClose(false);
    await windowManager.close();
  }

  bool _released = false;
  void _release() {
    if (_released) return;
    _released = true;
    if (widget.engine == null) windowManager.removeListener(this);
    refresh?.cancel();
    preview.dispose();
    jobs.dispose();
    catalog.dispose();
    exports.dispose();
    book.dispose();
  }

  @override
  void dispose() {
    _release();
    keyboard.dispose();
    viewport.dispose();
    super.dispose();
  }

  void _rebuild() {
    if (mounted && !_released) setState(() {});
  }

  void _onCatalog() {
    if (history != null && history!.id != photo?.id) {
      _load(photo);
    }
    _rebuild();
  }

  bool peek = false, picking = false, warnings = false;
  void _pick() {
    if (tool != 'edit') _tool('edit');
    if (compare) _compare();
    setState(() => picking = !picking);
  }

  void _warn() {
    warnings = !warnings;
    _render();
    _rebuild();
  }

  Future<void> _neutral(Offset point) async {
    if (photo?.digest == null) return;
    final snapshot = recipe;
    final source = photo!;
    setState(() => picking = false);
    try {
      final result = await preview.engine.request({
        'op': 'neutral',
        'expected': ?source.digest,
        'path': source.path,
        'recipe': only(snapshot, geometry),
        'point': [point.dx, point.dy],
      });
      if (!mounted ||
          !developing ||
          photo?.id != source.id ||
          !identical(snapshot, recipe) ||
          tool != 'edit') {
        return;
      }
      final m = result.info;
      _change(
        {...recipe, 'temperature': m['temperature'], 'tint': m['tint']},
        true,
        'Neutral balance',
      );
      _snack(
        'Sampled ${m['count']} pixels   ·   Temperature ${m['temperature']}   ·   Tint ${m['tint']}${m['limited'] == true ? '   ·   Limit reached' : ''}',
      );
    } catch (e) {
      _snack(e.toString());
    }
  }

  void _zoom() => _rebuild();
  void _peek(bool value) {
    if (peek == value || !developing || tool != 'edit') return;
    peek = value;
    if (!compare &&
        (value && preview.original == null || !value && preview.loading)) {
      _render();
    }
    _rebuild();
  }

  void _load(Photo? item) {
    _candidate = null;
    history = null;
    viewport.fit();
    preview.clear();
    picking = compare = peek = false;
    mask = -1;
    tool = 'edit';
    if (item == null || drawer != 'Looks') drawer = '';
    zen = false;
    if (item == null) {
      preview.engine.releaseAfterDrain();
      return;
    }
    history = History(book, item.id, item.recipe);
    recipe = history!.value;
    _render();
  }

  void _open([Photo? target]) {
    final item = target ?? photo;
    if (item == null) return;
    _commitDraft();
    keyboard.requestFocus();
    if (photo?.id != item.id) catalog.select(item.id);
    if (history?.id != item.id) _load(item);
    _rebuild();
  }

  void _library() {
    if (!developing) return;
    _commitDraft();
    _load(null);
    _rebuild();
  }

  void _render({bool draft = false}) {
    if (!developing) return;
    preview.render(
      photo!.path,
      _candidate == null ? recipe : previewLook(recipe, _candidate!),
      digest: photo!.digest,
      comparing: compare || peek,
      crop: tool == 'crop',
      // The drawer leaves a much smaller fit canvas. Don't process a 2K
      // frame for each passing tile. Applying, zoom and split stay full size.
      edge: _candidate != null && viewport.zoom == 1 && !compare && !peek
          ? 960
          : 2048,
      draft: draft,
      warnings: warnings,
    );
  }

  void _tool(String value) {
    if (value != tool) {
      _commitDraft();
      _candidate = null;
      if (drawer == 'Looks' && value != 'edit') drawer = '';
      tool = value;
      picking = compare = peek = false;
      viewport.fit();
      if (value == 'mask' &&
          mask < 0 &&
          (recipe['masks'] as List? ?? []).isNotEmpty) {
        mask = 0;
      }
      _render();
      _rebuild();
    }
  }

  void _compare() {
    if (tool != 'edit') _tool('edit');
    picking = false;
    compare = !compare;
    _render();
    _rebuild();
  }

  void _commitDraft() {
    if (developing &&
        history!.id == photo!.id &&
        !identical(recipe, history!.value)) {
      _change(recipe, true);
    }
  }

  void _change(Recipe value, bool done, [String? title]) {
    if (!developing) return;
    if (_candidate != null) {
      preview.timeLook(null);
      preview.queue.invalidate();
    }
    _candidate = null;
    final previous = history!.value;
    recipe = value;
    if (mask >= (recipe['masks'] as List? ?? []).length) mask = -1;
    if (done) {
      final key =
          {...value.keys, ...previous.keys}
              .where((k) => jsonEncode(previous[k]) != jsonEncode(value[k]))
              .firstOrNull ??
          'Adjustment';
      final name =
          title ??
          const {
            'sat': 'Color mix',
            'lum': 'Color mix',
            'turns': 'Rotate',
            'masks': 'Local adjustment',
          }[key] ??
          '${key[0].toUpperCase()}${key.substring(1)}';
      if (history!.add(name, value)) _save();
    }
    // A crop drag only changes the overlay; the working canvas is uncropped.
    if (tool != 'crop' ||
        optics.any((k) => value[k] != previous[k]) ||
        value['turns'] != previous['turns'] ||
        value['flip'] != previous['flip'] ||
        done) {
      _render(draft: !done);
    }
    _rebuild();
  }

  void _save() {
    final id = history!.id;
    catalog.saveRecipe(id, recipe);
    final item = catalog.byId(id)!;
    if (refresh?.isActive ?? false) {
      refresh!.cancel();
      if (_thumbnail?.id != id && _thumbnail != null) {
        unawaited(jobs.refresh(_thumbnail!));
      }
    }
    _thumbnail = item;
    refresh = Timer(
      const Duration(milliseconds: 400),
      () => jobs.refresh(item),
    );
  }

  Photo? _thumbnail;
  void _restore(int index) {
    final h = history!;
    if (index < 0 || index >= h.entries.length) return;
    _candidate = null;
    preview.queue.invalidate();
    h.index = index;
    recipe = h.value;
    mask = -1;
    _save();
    _render();
    _rebuild();
  }

  void _next(int step) {
    final all = catalog.visible;
    final i = catalog.position(photo?.id) + step;
    if (i >= 0 && i < all.length) _open(all[i]);
  }

  Future<void> _name(bool style) async {
    final id = style ? null : photo!.id;
    final snapshot = recipe;
    final names = style ? book.styles : book.versions(id!);
    final name = await nameDialog(
      context,
      style ? 'Save look' : 'Save version',
      {...names.map((e) => e.name), if (style) ...builtIns.map((e) => e.name)},
    );
    if (name == null || !mounted) return;
    book.save(id, name, snapshot);
    if (style) book.lastGroup = myLooks;
    _rebuild();
  }

  Future<void> _survey() async {
    if (photo == null || catalog.visible.length < 2) {
      _snack('Show at least two photos to compare');
      return;
    }
    _commitDraft();
    final ids = [
      photo!.id,
      for (final p in catalog.visible)
        if (p.id != photo!.id &&
            (catalog.selectionCount < 2 || catalog.isSelected(p.id)))
          p.id,
    ];
    preview.engine.releaseAfterDrain();
    final selected = await showDialog<int>(
      context: context,
      useSafeArea: false,
      builder: (_) => Survey(catalog: catalog, ids: ids, worker: widget.engine),
    );
    if (!mounted || selected == null) return;
    if (catalog.position(selected) < 0) {
      catalog.browse();
    }
    _open(catalog.byId(selected));
  }

  void _copy() {
    if (photo == null) return;
    final current = developing ? recipe : photo!.recipe;
    copied = {...globalStyle(current), ...only(current, optics)};
    _rebuild();
    _snack('Look copied • Crop and masks stay with the photo');
  }

  Future<void> _paste({bool selective = false}) async {
    final source = copied;
    if (source == null || photo == null) return;
    final count = developing ? 1 : catalog.selectionCount;
    final transfer = selective || count > 1
        ? await syncDialog(context, source, count)
        : null;
    if (!mounted ||
        photo == null ||
        (selective || count > 1) && transfer == null) {
      return;
    }
    Recipe apply(Recipe old) =>
        transfer?.apply(source, old) ??
        {...only(old, local), ...globalStyle(source)};
    if (developing) {
      _change(apply(recipe), true, 'Paste look');
      return;
    }
    final targets = catalog.selected;
    final changes = <int, Recipe>{};
    book.batch(() {
      for (final item in targets) {
        final r = apply(item.recipe);
        final h = History(book, item.id, item.recipe);
        if (h.add('Paste look', r)) changes[item.id] = r;
      }
    });
    catalog.saveEach(changes);
    final applied = {
      for (final id in changes.keys) id: catalog.byId(id)!.recipe,
    };
    for (final id in changes.keys) {
      unawaited(jobs.refresh(catalog.byId(id)!));
    }
    _snack(
      'Look applied to ${changes.length}',
      action: changes.isEmpty
          ? null
          : SnackBarAction(
              label: 'Undo',
              onPressed: () {
                final previous = <int, Recipe>{
                  for (final item in targets)
                    if (applied.containsKey(item.id) &&
                        identical(
                          catalog.byId(item.id)?.recipe,
                          applied[item.id],
                        ))
                      item.id: item.recipe,
                };
                catalog.saveEach(previous);
                for (final id in previous.keys) {
                  unawaited(jobs.refresh(catalog.byId(id)!));
                }
                if (developing && previous.containsKey(photo!.id)) {
                  _load(photo);
                  _rebuild();
                }
              },
            ),
    );
  }

  void _snack(String message, {SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          width: 460,
          duration: const Duration(seconds: 3),
          content: Text(message),
          action: action,
        ),
      );
  }

  void _report(String label, [String? folder]) {
    final prog = jobs.progress;
    final errors = List<String>.of(prog.errors);
    final added = prog.succeeded - prog.existing;
    final msg =
        '$label $added photo${added == 1 ? '' : 's'}${prog.existing > 0 ? '  ·  ${prog.existing} already in Library' : ''}${prog.cancelled ? ' • Stopped' : ''}';
    if (errors.isEmpty) {
      _snack(
        msg,
        action: folder == null
            ? null
            : SnackBarAction(
                label: 'Show folder',
                onPressed: () =>
                    Process.start('explorer.exe', [p.normalize(folder)]),
              ),
      );
      return;
    }
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$msg • ${errors.length} skipped'),
        content: SizedBox(
          width: 450,
          child: SingleChildScrollView(
            child: SelectableText(errors.take(50).join('\n\n'), style: text),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void>? _writing;
  bool exchanging = false;
  Future<void> _exchange() async {
    final old = photo;
    if (old == null || exchanging || closing) return;
    final snapshot = Sidecar.capture(old);
    bool unchanged() =>
        mounted &&
        !closing &&
        photo?.id == old.id &&
        photo!.path == old.path &&
        jsonEncode(Sidecar.capture(photo!)) == jsonEncode(snapshot);
    setState(() => exchanging = true);
    try {
      final file = await Sidecar.inspect(old);
      if (!unchanged()) return;
      if (!mounted) return;
      final action = await reviewSidecar(context, old, file);
      if (action == null || !unchanged()) return;
      if (action == Exchange.write) {
        // The exchange reports any error. The close barrier waits for lock
        // release and cleanup even when the save fails.
        final write = file.write(old, replace: file.data != null);
        _writing = write.catchError((Object _) {});
        try {
          await write;
        } finally {
          _writing = null;
        }
        _snack('Saved ${p.basename(file.file.path)}');
        return;
      }
      final verified = await Sidecar.inspect(old);
      final incoming = action == Exchange.read ? file.data! : file.backup!;
      if (!unchanged() ||
          jsonEncode(incoming) !=
              jsonEncode(
                action == Exchange.read ? verified.data : verified.backup,
              )) {
        throw StateError('Settings changed. Review the sidecar again.');
      }
      void apply(Recipe data, String label) {
        final current = catalog.byId(old.id)!;
        History(book, old.id, current.recipe).add(label, data['recipe']);
        final next = catalog.restoreSettings(old.id, data);
        unawaited(jobs.refresh(next));
        if (developing && photo?.id == old.id) _load(next);
        _rebuild();
      }

      apply(
        incoming,
        action == Exchange.read ? 'Use sidecar' : 'Recover backup',
      );
      _snack(
        'Restored edits, rating, flag and tags',
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            final latest = catalog.byId(old.id);
            if (latest != null &&
                latest.path == old.path &&
                jsonEncode(Sidecar.capture(latest)) == jsonEncode(incoming)) {
              apply(snapshot, 'Undo exchange');
            }
          },
        ),
      );
    } catch (e) {
      _snack('Portable edits: $e');
    } finally {
      if (mounted) setState(() => exchanging = false);
    }
  }

  Future<void> _locate() async {
    final old = photo!;
    if (old.digest == null) {
      _snack(
        'No identity on file. Restore the original path and use Catalog care.',
      );
      return;
    }
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: 'Locate ${old.name}',
      type: FileType.custom,
      allowedExtensions: formats.split(' '),
    );
    final path = result?.files.single.path;
    if (path == null || !mounted || !identical(photo, old)) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Relink original?'),
        content: SizedBox(
          width: 410,
          child: Text(
            'Check $path against the saved SHA-256 for ${old.name}? Only an exact match will reconnect. Edits, ratings and history stay intact. Existing exports keep the old path.',
            style: text,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Relink'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final replaced = await jobs.relink(old, path);
      if (!mounted) return;
      if (photo?.id == replaced.id) {
        _load(replaced);
        _rebuild();
      }
      _snack('Relinked ${replaced.name}');
    } catch (e) {
      _snack(e.toString());
    }
  }

  Future<void> _choose() async {
    if (busy) return;
    final folder = await pickImport(context);
    if (folder == null || !mounted) return;
    final paths = <String>[];
    if (folder) {
      final dir = await FilePicker.platform.getDirectoryPath();
      if (dir != null) paths.add(dir);
    } else {
      final files = await FilePicker.platform.pickFiles(
        allowMultiple: true,
        type: FileType.custom,
        allowedExtensions: formats.split(' '),
      );
      if (files != null) paths.addAll(files.paths.nonNulls);
    }
    if (mounted && paths.isNotEmpty) await _import(paths);
  }

  Future<void> _import(List<String> paths, {bool open = false}) async {
    if (busy || closing) return;
    _library();
    final item = await jobs.import(paths);
    if (!mounted || closing) return;
    if (item != null) {
      if (catalog.position(item.id) < 0) catalog.browse();
      catalog.select(item.id);
      if (open) _open(item);
    }
    if (!open || jobs.progress.errors.isNotEmpty) _report('Imported');
  }

  Future<void> _export() async {
    if (busy || photo == null) return;
    _commitDraft();
    final targets = developing ? [photo!] : catalog.selected;
    if (targets.isEmpty) return;
    if (targets.any((p) => p.digest == null)) {
      _snack(
        'Confirm older originals before export.',
        action: SnackBarAction(label: 'Catalog care', onPressed: _care),
      );
      return;
    }
    if (developing && preview.error != null) {
      _snack('Reconnect the original before exporting this photo.');
      return;
    }
    final spec = await showDialog<ExportSpec>(
      context: context,
      builder: (_) => ExportDialog(
        source: targets.first.path,
        count: targets.length,
        previous: exports.previous,
      ),
    );
    if (spec == null || !mounted) return;
    if (closing) return;
    exports.add(targets, spec);
    _snack(
      '${targets.length} queued${exports.paused ? ' • Paused' : ''}',
      action: SnackBarAction(
        label: 'View queue',
        onPressed: () => deliveries(context, exports),
      ),
    );
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (closing) return KeyEventResult.ignored;
    if (event is KeyUpEvent &&
        event.logicalKey == LogicalKeyboardKey.backslash &&
        peek) {
      _peek(false);
      return KeyEventResult.handled;
    }
    if (event is KeyUpEvent ||
        FocusManager.instance.primaryFocus?.context?.widget is EditableText ||
        FocusManager.instance.primaryFocus?.context
                ?.findAncestorWidgetOfExactType<EditableText>() !=
            null ||
        ModalRoute.of(context)?.isCurrent != true) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final hardware = HardwareKeyboard.instance;
    if (hardware.isAltPressed) return KeyEventResult.ignored;
    final ctrl = hardware.isControlPressed;
    final k = key.keyLabel.toUpperCase();
    if (ctrl) {
      if (!developing && k == 'Z' && !hardware.isShiftPressed) {
        if (event is KeyDownEvent && !catalog.undoCull()) {
          _snack('No rating or flag changes to undo');
        }
      } else if (k == 'S' && photo != null) {
        _exchange();
      } else if (k == 'I') {
        _choose();
      } else if (k == 'E' && hardware.isShiftPressed) {
        _export();
      } else if (k == 'C') {
        _copy();
      } else if (k == 'V') {
        if (event is KeyDownEvent) _paste(selective: hardware.isShiftPressed);
      } else if (developing && (k == 'Z' || k == 'Y')) {
        _restore(
          history!.index + (k == 'Y' || hardware.isShiftPressed ? 1 : -1),
        );
      } else {
        return KeyEventResult.ignored;
      }
    } else if (k == '?' || k == '/' && hardware.isShiftPressed) {
      shortcuts(context);
    } else if (k == 'A' && event is KeyDownEvent) {
      catalog.toggleAdvance();
      _snack(catalog.advance ? 'Auto-advance on' : 'Auto-advance off');
    } else if (key == LogicalKeyboardKey.f8 && event is KeyDownEvent) {
      _care();
    } else if (k == 'Q' && event is KeyDownEvent) {
      _survey();
    } else if (k == 'G') {
      _library();
    } else if (k == 'D') {
      _open();
    } else if (!developing) {
      return KeyEventResult.ignored;
    } else if (key == LogicalKeyboardKey.escape) {
      if (picking) {
        setState(() => picking = false);
      } else if (zen) {
        setState(() => zen = false);
      } else if (compare) {
        _compare();
      } else if (tool != 'edit') {
        _tool('edit');
      } else if (drawer.isNotEmpty) {
        if (_candidate != null) _tryLook(null);
        setState(() => drawer = '');
      } else {
        _library();
      }
    } else if (key == LogicalKeyboardKey.tab) {
      if (_candidate != null) _tryLook(null);
      setState(() => zen = !zen);
    } else if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight) {
      _next(key == LogicalKeyboardKey.arrowLeft ? -1 : 1);
    } else if (k == 'W' && event is KeyDownEvent) {
      _pick();
    } else if (k == 'J' && event is KeyDownEvent) {
      _warn();
    } else if (k == 'F') {
      viewport.fit();
    } else if (k == 'Z' && event is KeyDownEvent) {
      viewport.toggleActual();
    } else if (key == LogicalKeyboardKey.backslash) {
      _peek(true);
    } else if (k == 'L') {
      _toggle('Looks');
    } else if (k == 'H') {
      _toggle('History');
    } else if (k == 'B') {
      _compare();
    } else if (const {'E', 'C', 'M'}.contains(k)) {
      _tool({'E': 'edit', 'C': 'crop', 'M': 'mask'}[k]!);
    } else if (const {'P', 'X', 'U'}.contains(k)) {
      if (event is KeyRepeatEvent) return KeyEventResult.handled;
      _commitDraft();
      catalog.cull(
        [photo!.id],
        flag: k == 'U'
            ? 0
            : k == 'P'
            ? 1
            : -1,
      );
    } else if ((int.tryParse(k) ?? 10) <= 5) {
      if (event is KeyDownEvent) {
        _commitDraft();
        catalog.cull([photo!.id], stars: int.parse(k));
      }
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Focus(
        autofocus: true,
        focusNode: keyboard,
        onKeyEvent: _key,
        child: DropTarget(
          enable: widget.engine == null && !busy && !maintenance && !closing,
          onDragEntered: (_) => setState(() => dropping = true),
          onDragExited: (_) => setState(() => dropping = false),
          onDragDone: (details) {
            setState(() => dropping = false);
            _import(details.files.map((e) => e.path).toList());
          },
          child: Stack(
            children: [
              Column(
                children: [
                  if (!zen)
                    TopBar(
                      library: _library,
                      care: _care,
                      help: () => shortcuts(context),
                      import: _choose,
                      export: _export,
                      edit: photo == null ? null : _open,
                      developing: developing,
                      hasSelection: photo != null,
                      progress: jobs.progress,
                      queue: exports,
                      showQueue: () => deliveries(context, exports),
                    ),
                  Expanded(
                    child: developing
                        ? _develop()
                        : LibraryView(
                            catalog: catalog,
                            onImport: _choose,
                            onOpen: _open,
                            onExport: _export,
                            onCompare: _survey,
                            onPaste: _paste,
                            onCopy: _copy,
                            canPaste: copied != null,
                          ),
                  ),
                ],
              ),
              if (dropping)
                Positioned.fill(
                  child: Container(
                    color: base.withValues(alpha: .92),
                    alignment: Alignment.center,
                    child: const Text(
                      'Drop to import photos and folders',
                      style: TextStyle(fontSize: 22, color: gold),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
