import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'engine.dart';
import 'library/library.dart';
import 'edits.dart';

const formats =
    'jpg jpeg png webp tif tiff ari arw cr2 cr3 crm crw dcr dcs dng erf iiq kdc mef mos mrw nef nrw orf ori pef raf raw rw2 rwl srw 3fr fff x3f qtk';

class JobProgress extends ChangeNotifier {
  int total = 0, finished = 0, existing = 0;
  bool running = false, cancelled = false;
  final errors = <String>[];
  String label = '';
  int get succeeded => finished - errors.length;
  void notify() => notifyListeners();
  Completer<void>? _done;
  Future<void> get idle => _done?.future ?? Future.value();
  void cancel() {
    cancelled = true;
    notifyListeners();
  }

  void start(String name) {
    _done = Completer<void>();
    running = true;
    cancelled = false;
    label = name;
    total = finished = existing = 0;
    errors.clear();
    notifyListeners();
  }

  void step() {
    finished++;
    notifyListeners();
  }

  void end() {
    running = false;
    _done?.complete();
    _done = null;
    notifyListeners();
  }
}

class PhotoJobs {
  final Catalog catalog;
  final Directory cache;
  final ImageWorker _imports, _updates;
  final progress = JobProgress();
  PhotoJobs(this.catalog, this.cache, {String? engine})
    : _imports = ImageWorker(
        path: engine,
        idleTimeout: const Duration(seconds: 5),
      ),
      _updates = ImageWorker(
        path: engine,
        idleTimeout: const Duration(seconds: 5),
      ) {
    cache.createSync(recursive: true);
  }
  bool _closed = false;
  void dispose() {
    _closed = true;
    _imports.dispose();
    _updates.dispose();
    progress.dispose();
  }

  String _key(String path, FileStat stamp, Recipe recipe) => sha256
      .convert(
        utf8.encode(
          jsonEncode([
            path,
            stamp.size,
            stamp.modified.microsecondsSinceEpoch,
            recipe,
          ]),
        ),
      )
      .toString();
  Future<String> _store(String key, RenderResult frame) async {
    final file = File(p.join(cache.path, '$key.jpg'));
    if (!await file.exists()) {
      final tmp = File(
        '${file.path}.$pid.${DateTime.now().microsecondsSinceEpoch}.tmp',
      );
      await tmp.writeAsBytes(frame.data, flush: true);
      try {
        await tmp.rename(file.path);
      } on FileSystemException {
        if (!await file.exists()) rethrow;
        await tmp.delete();
      }
    }
    return file.path;
  }

  Future<Photo?> import(List<String> sources) async {
    if (progress.running) return null;
    progress.start('Importing');
    Photo? first;
    final added = <int>{};
    try {
      final extensions = formats.split(' ').map((e) => '.$e').toSet();
      final paths = <String>{};
      final unreadable = <String>[];
      for (final source in sources) {
        if (progress.cancelled || _closed) break;
        final absolute = p.normalize(p.absolute(source));
        if (await FileSystemEntity.isDirectory(absolute)) {
          try {
            await for (final item in Directory(
              absolute,
            ).list(recursive: true, followLinks: false)) {
              if (progress.cancelled || _closed) break;
              if (item is File &&
                  extensions.contains(p.extension(item.path).toLowerCase()) &&
                  !p.isWithin(cache.path, item.path)) {
                paths.add(item.path);
              }
            }
          } on FileSystemException catch (e) {
            unreadable.add('${p.basename(absolute)}: ${e.message}');
          }
        } else {
          paths.add(absolute);
        }
      }
      if (_closed) return null;
      progress.total = paths.length + unreadable.length;
      progress.errors.addAll(unreadable);
      progress.finished = unreadable.length;
      progress.notify();
      for (final path in paths) {
        if (progress.cancelled || _closed) break;
        try {
          final stat = await File(path).stat();
          final cached = catalog.byPath(path);
          if (cached != null && cached.digest == null) {
            throw const FormatException(
              'Older catalog entry. Confirm this source in Catalog care before importing it again.',
            );
          }
          if (cached != null &&
              stat.type == FileSystemEntityType.file &&
              cached.thumbnail ==
                  p.join(
                    cache.path,
                    '${_key(path, stat, cached.recipe)}.jpg',
                  ) &&
              await File(cached.thumbnail).exists()) {
            await verify(cached);
            if (_closed) return null;
            progress.existing++;
            first ??= catalog.byId(cached.id);
            progress.step();
            continue;
          }
          final response = await _imports.request({
            'op': 'thumb',
            'fingerprint': true,
            'expected': ?cached?.digest,
            'size': 512,
            'path': path,
          });
          final target = await _store(_key(path, stat, {}), response);
          if (_closed) return null;
          if (cached != null) progress.existing++;
          final photo = catalog.add(path, target, response.info);
          if (photo.edited) unawaited(refresh(photo));
          first ??= photo;
          if (cached == null) added.add(photo.id);
        } catch (e) {
          progress.errors.add('${p.basename(path)}: $e');
        }
        if (!_closed) progress.step();
      }
      return first;
    } finally {
      if (!_closed) {
        try {
          catalog.lastImport(added);
        } finally {
          progress.end();
        }
      }
    }
  }

  Future<void> verify(Photo item) async {
    if (item.digest == null) {
      throw const FormatException('No recorded identity');
    }
    await _imports.request({
      'op': 'identify',
      'path': item.path,
      'expected': item.digest,
    });
  }

  Future<Photo> relink(
    Photo old,
    String path, {
    bool trustCurrent = false,
  }) async {
    if (old.digest == null && !(trustCurrent && path == old.path)) {
      throw const FormatException(
        'No saved identity. Restore the original to its old location first.',
      );
    }
    final owner = catalog.byPath(path);
    if (owner != null && owner.id != old.id) {
      throw StateError('This file already belongs to another photo.');
    }
    final stat = await File(path).stat();
    final frame = await _imports.request({
      'op': 'thumb',
      'path': path,
      'fingerprint': true,
      'expected': ?old.digest,
      'size': 512,
      // Force full decode rather than accepting an embedded RAW thumbnail.
      'recipe': old.recipe,
    });
    final thumbnail = await _store(_key(path, stat, old.recipe), frame);
    await _imports.request({
      'op': 'identify',
      'path': path,
      'expected': frame.info['sha256'],
    });
    if (_closed || !identical(old, catalog.byId(old.id))) {
      throw StateError('Photo changed. Choose it again.');
    }
    _pending.remove(old.id);
    return catalog.relink(old.id, path, thumbnail, frame.info);
  }

  /// If shutdown interrupted a thumbnail write, re-create it from the saved
  /// recipe. Keep the last preview available when the drive is disconnected.
  Future<void> repairPreviews() async {
    for (final photo in catalog.photos) {
      if (_closed) return;
      if (photo.digest == null) continue;
      if (!photo.edited && await File(photo.thumbnail).exists()) continue;
      if (_closed || !identical(catalog.byId(photo.id), photo)) continue;
      final stat = await File(photo.path).stat();
      if (_closed ||
          !identical(catalog.byId(photo.id), photo) ||
          stat.type != FileSystemEntityType.file) {
        continue;
      }
      final expected = p.join(
        cache.path,
        '${_key(photo.path, stat, photo.recipe)}.jpg',
      );
      if (expected != photo.thumbnail || !await File(expected).exists()) {
        if (!_closed && identical(catalog.byId(photo.id), photo)) {
          await refresh(photo);
        }
      }
    }
  }

  final _pending = <int, Photo>{};
  bool _updating = false;
  Future<void> refresh(Photo item) async {
    if (_closed || item.digest == null) return;
    _pending[item.id] = item;
    if (_updating) return;
    _updating = true;
    try {
      while (!_closed && _pending.isNotEmpty) {
        final photo = _pending.remove(_pending.keys.first)!;
        try {
          final stat = await File(photo.path).stat();
          final key = _key(photo.path, stat, photo.recipe);
          var target = p.join(cache.path, '$key.jpg');
          if (!await File(target).exists()) {
            final frame = await _updates.request({
              'op': 'thumb',
              'path': photo.path,
              'expected': ?photo.digest,
              'size': 512,
              if (photo.edited) 'recipe': photo.recipe,
            });
            target = await _store(key, frame);
          }
          final latest = _closed ? null : catalog.byId(photo.id);
          if (latest != null &&
              latest.path == photo.path &&
              identical(latest.recipe, photo.recipe) &&
              !_pending.containsKey(photo.id)) {
            catalog.updateThumbnail(photo.id, target);
          }
        } catch (e) {
          if (!_closed) debugPrint('Preview update failed: $e');
        }
      }
    } finally {
      _updating = false;
    }
  }
}
