import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'engine.dart';
import 'edits.dart';
import 'library/catalog.dart';

class ExportSpec {
  final String folder, extension, suffix, profile;
  final bool number, skip;
  final int size, quality;
  const ExportSpec(
    this.folder, {
    this.extension = 'jpg',
    this.profile = 'srgb',
    this.size = 0,
    this.quality = 94,
    this.suffix = '-developed',
    this.number = false,
    this.skip = false,
  });
  factory ExportSpec.from(Recipe json) => ExportSpec(
    json['folder'],
    extension: json['extension'],
    profile: json['profile'] ?? 'srgb',
    size: json['size'],
    quality: json['quality'],
    suffix: json['suffix'],
    number: json['number'],
    skip: json['skip'],
  );
  Recipe get json => {
    'folder': folder,
    'extension': extension,
    'profile': profile,
    'size': size,
    'quality': quality,
    'suffix': suffix,
    'number': number,
    'skip': skip,
  };
  bool get valid =>
      p.isAbsolute(folder) &&
      const {'p3', 'srgb'}.contains(profile) &&
      const {'jpg', 'png', 'tif', 'tiff'}.contains(extension) &&
      size >= 0 &&
      size <= 65535 &&
      quality >= 1 &&
      quality <= 100 &&
      suffix.length <= 60 &&
      !RegExp(r'[<>:"/\\|?*\x00-\x1f]').hasMatch(suffix);
  String stem(String source, int index) =>
      '${number ? '${index.toString().padLeft(3, '0')}-' : ''}${p.basenameWithoutExtension(source)}$suffix';
  Future<String?> destination(String source, int index) async {
    if (!valid) throw const FormatException('Invalid export settings');
    final name = stem(source, index);
    for (int i = 1; i <= 10000; i++) {
      final target = p.join(folder, '$name${i == 1 ? '' : '-$i'}.$extension');
      if (await FileSystemEntity.type(target, followLinks: false) ==
          FileSystemEntityType.notFound) {
        return target;
      }
      if (skip) return null;
    }
    throw StateError('Too many files with this name');
  }
}

enum Stage { waiting, rendering, finished, skipped, failed, cancelled }

class Delivery {
  final int id, sequence;
  final String path;
  final String? digest;
  final Recipe recipe;
  final ExportSpec spec;
  Stage stage;
  String note;
  Delivery(
    this.id,
    this.sequence,
    this.path,
    this.digest,
    this.recipe,
    this.spec,
    this.stage,
    this.note,
  );
  bool get pending => stage == Stage.waiting || stage == Stage.rendering;
}

/// A queued job owns a snapshot, not the catalog selection. Only one file is
/// encoded at once. A crash between publish and acknowledgment must not cause
/// a second export on launch: leave that row for explicit review.
class ExportQueue extends ChangeNotifier {
  final Database db;
  final ImageWorker worker;
  final _entries = <Delivery>[];
  List<Delivery> get entries => List.unmodifiable(_entries);
  bool paused = false, _closed = false;
  Future<void>? _pump;
  Future<void> get idle => _pump ?? Future.value();
  int get pending => _entries.where((e) => e.pending).length;
  int get failed => _entries.where((e) => e.stage == Stage.failed).length;
  ExportSpec? get previous => _entries.lastOrNull?.spec;
  ExportQueue(this.db, {String? engine})
    : worker = ImageWorker(
        path: engine,
        idleTimeout: const Duration(seconds: 3),
      ) {
    db.execute(
      'CREATE TABLE IF NOT EXISTS exports(id INTEGER PRIMARY KEY, source TEXT, recipe TEXT, settings TEXT, seq INTEGER, state TEXT, note TEXT)',
    );
    db.execute(
      "UPDATE exports SET state='failed',note='Interrupted. Check the destination before retrying.' WHERE state='rendering'",
    );
    for (final row in db.select('SELECT * FROM exports ORDER BY id')) {
      final settings = jsonDecode(row['settings']);
      final legacy = settings['sha256'] == null;
      final blocked =
          legacy && const {'waiting', 'failed'}.contains(row['state']);
      _entries.add(
        Delivery(
          row['id'],
          row['seq'],
          row['source'],
          settings['sha256'],
          jsonDecode(row['recipe']),
          ExportSpec.from(settings),
          blocked ? Stage.failed : Stage.values.byName(row['state']),
          blocked
              ? 'No original identity. Check the destination, confirm the photo in Catalog care and queue a new export.'
              : row['note'],
        ),
      );
    }
    paused = pending > 0;
  }
  void add(List<Photo> photos, ExportSpec spec) {
    if (!spec.valid) throw const FormatException('Invalid export settings');
    if (photos.any((photo) => photo.digest == null)) {
      throw const FormatException('Confirm originals in Catalog care first.');
    }
    final batch = <Delivery>[];
    db.execute('BEGIN IMMEDIATE');
    try {
      for (final photo in photos) {
        final sequence = batch.length + 1;
        db.execute(
          "INSERT INTO exports(source,recipe,settings,seq,state,note) VALUES (?,?,?,?,'waiting','')",
          [
            photo.path,
            jsonEncode(photo.recipe),
            jsonEncode({...spec.json, 'sha256': ?photo.digest}),
            sequence,
          ],
        );
        batch.add(
          Delivery(
            db.lastInsertRowId,
            sequence,
            photo.path,
            photo.digest,
            photo.recipe,
            spec,
            Stage.waiting,
            '',
          ),
        );
      }
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
    _entries.addAll(batch);
    _wake();
  }

  void _mark(Delivery entry, Stage stage, [String note = '']) {
    db.execute('UPDATE exports SET state=?,note=? WHERE id=?', [
      stage.name,
      note,
      entry.id,
    ]);
    entry.stage = stage;
    entry.note = note;
    notifyListeners();
  }

  bool get rendering => _entries.any((e) => e.stage == Stage.rendering);

  void pause(bool value) {
    paused = value;
    _wake();
  }

  void cancel(Delivery entry) {
    if (entry.stage == Stage.waiting) _mark(entry, Stage.cancelled);
  }

  void retry(Delivery entry) {
    if (entry.digest == null ||
        entry.stage != Stage.failed && entry.stage != Stage.cancelled) {
      return;
    }
    _mark(entry, Stage.waiting);
    _wake();
  }

  void clear() {
    db.execute(
      "DELETE FROM exports WHERE state IN ('finished','skipped','cancelled')",
    );
    _entries.removeWhere((e) => !e.pending && e.stage != Stage.failed);
    notifyListeners();
  }

  void dismiss(Delivery entry) {
    if (entry.pending) return;
    db.execute('DELETE FROM exports WHERE id=?', [entry.id]);
    _entries.remove(entry);
    notifyListeners();
  }

  void _wake() {
    notifyListeners();
    if (paused || _closed || _pump != null || pending == 0) return;
    _pump = Future.microtask(_run).whenComplete(() {
      _pump = null;
      if (!_closed && !paused && pending > 0) _wake();
    });
  }

  Future<void> _run() async {
    while (!_closed && !paused) {
      final job = _entries.where((e) => e.stage == Stage.waiting).firstOrNull;
      if (job == null) break;
      _mark(job, Stage.rendering);
      try {
        final output = await job.spec.destination(job.path, job.sequence);
        if (_closed) return;
        if (output == null) {
          _mark(job, Stage.skipped, 'File exists');
          continue;
        }
        await worker.request({
          'op': 'export',
          'path': job.path,
          'expected': ?job.digest,
          'output': output,
          'size': job.spec.size,
          'quality': job.spec.quality,
          'profile': job.spec.profile,
          'recipe': job.recipe,
        });
        if (!_closed) _mark(job, Stage.finished, output);
      } catch (e) {
        if (!_closed) _mark(job, Stage.failed, e.toString());
      }
    }
  }

  @override
  void dispose() {
    _closed = true;
    worker.dispose();
    super.dispose();
  }
}
