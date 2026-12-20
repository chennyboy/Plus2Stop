import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/open.dart';
import 'package:sqlite3/sqlite3.dart';
import 'edits.dart';
import 'library/catalog.dart';

/// The default catalog never moves. A restore gets a new directory and is
/// published with a single pointer change, not two live database replacements.
class Vault {
  final String home;
  Vault(this.home);
  static const _files = ['library.sqlite', 'history.sqlite'];
  static const _manifest = 'Plus2Stop-backup.json';

  // Keep the old databases, recovery pointer and lock together in place.
  static String defaultHome(Map<String, String> env) {
    final custom = env['PLUS2STOP_HOME'] ?? env['LUMAFORGE_HOME'];
    if (custom != null) return custom;
    final local =
        env['LOCALAPPDATA'] ??
        p.join(env['HOME']!, 'Library', 'Application Support');
    final current = p.join(local, 'Plus2Stop');
    final legacy = p.join(local, 'LumaForge');
    return !Directory(current).existsSync() && Directory(legacy).existsSync()
        ? legacy
        : current;
  }

  static File _manifestIn(String root) {
    final current = File(p.join(root, _manifest));
    return current.existsSync()
        ? current
        : File(p.join(root, 'LumaForge-backup.json'));
  }

  Directory get backups => Directory(p.join(home, 'Backups'));
  File get _pointer => File(p.join(home, 'active-catalog.json'));
  String _resolve(String name) {
    if (name == '.') return home;
    if (!RegExp(r'^Recovered-[a-zA-Z0-9_-]+$').hasMatch(name)) {
      throw const FormatException('Invalid catalog location.');
    }
    return p.join(home, name);
  }

  String get active {
    final root = _pointer.existsSync()
        ? _resolve(jsonDecode(_pointer.readAsStringSync())['active'])
        : home;
    final present = _files
        .where((f) => File(p.join(root, f)).existsSync())
        .length;
    if (present == 1 || present == 0 && root != home) {
      throw StateError('Catalog files are missing. Restore a backup.');
    }
    return root;
  }

  String? get previous {
    if (!_pointer.existsSync()) return null;
    final name = jsonDecode(_pointer.readAsStringSync())['previous'];
    return name == null ? null : _resolve(name);
  }

  void activate(String root, {String? previous}) {
    String name(String path) => p.equals(path, home) ? '.' : p.basename(path);
    final key = name(root);
    if (!p.equals(_resolve(key), root) ||
        !_files.every((f) => File(p.join(root, f)).existsSync())) {
      throw StateError('Incomplete catalog.');
    }
    final file = File('${_pointer.path}.$pid.tmp')..createSync(exclusive: true);
    try {
      file.writeAsStringSync(
        jsonEncode({
          'active': key,
          if (previous != null) 'previous': name(previous),
        }),
        flush: true,
      );
      file.renameSync(_pointer.path);
    } finally {
      if (file.existsSync()) file.deleteSync();
    }
  }

  List<Directory> get recent {
    if (!backups.existsSync()) return [];
    return backups
        .listSync(followLinks: false)
        .whereType<Directory>()
        .where((d) => _manifestIn(d.path).existsSync())
        .toList()
      ..sort((a, b) => b.path.compareTo(a.path));
  }

  static Future<String> _hash(File f) async =>
      (await sha256.bind(f.openRead()).single).toString();
  static void _check(String root, int count, {bool restore = false}) {
    if (Platform.isWindows) {
      open.overrideFor(
        OperatingSystem.windows,
        () => DynamicLibrary.open('winsqlite3.dll'),
      );
    }
    for (final file in _files) {
      final db = sqlite3.open(p.join(root, file), mode: OpenMode.readWrite);
      try {
        db.execute('PRAGMA trusted_schema=OFF');
        if (db.select('PRAGMA integrity_check').single.values.single != 'ok' ||
            db.select('PRAGMA foreign_key_check').isNotEmpty) {
          throw const FormatException('Catalog integrity check failed.');
        }
        final library = file == _files.first;
        final tables = db
            .select("SELECT name FROM sqlite_master WHERE type='table'")
            .map((r) => r['name'])
            .toSet();
        if (!tables.containsAll(
          library
              ? ['photos', 'albums', 'membership', 'preferences', 'searches']
              : ['snapshots', 'styles', 'versions', 'exports'],
        )) {
          throw const FormatException('Incomplete catalog schema.');
        }
        if (library) {
          if (db.userVersion != 1 ||
              db.select('SELECT count(*) FROM photos').single.values.single !=
                  count) {
            throw const FormatException(
              'Catalog version or photo count mismatch.',
            );
          }
          if (restore) {
            // Never read stale preview files from another machine or catalog.
            db.execute("UPDATE photos SET thumbnail=? || id || '.jpg'", [
              p.join(root, 'thumbnails', 'pending-'),
            ]);
          }
        }
      } finally {
        db.dispose();
      }
    }
  }

  static Future<void> _seal(String root, int count) async {
    _check(root, count);
    final data = {
      'version': 1,
      'photos': count,
      'created': DateTime.now().toUtc().toIso8601String(),
      for (final f in _files) f: await _hash(File(p.join(root, f))),
    };
    await File(
      p.join(root, _manifest),
    ).writeAsString(jsonEncode(data), flush: true);
  }

  Future<Directory> save(
    Catalog catalog,
    EditBook book, {
    Directory? parent,
  }) async {
    final target = parent ?? backups;
    target.createSync(recursive: true);
    final stamp = DateTime.now().toIso8601String().replaceAll(':', '-');
    final dir = target.createTempSync('Plus2Stop-$stamp-');
    final root = dir.path;
    final count = catalog.photos.length;
    try {
      // No await between databases: the single writer isolate cannot interleave
      // edits. VACUUM INTO includes committed WAL pages without copying locks.
      catalog.snapshot(p.join(root, _files.first));
      book.db.execute('VACUUM INTO ?', [p.join(root, _files.last)]);
      await Isolate.run(() => _seal(root, count));
      return dir;
    } catch (_) {
      await dir.delete(recursive: true);
      rethrow;
    }
  }

  Future<Directory> restore(Directory backup) async {
    final source = backup.path;
    final dest = Directory(home).createTempSync('Recovered-');
    final root = dest.path;
    try {
      await Isolate.run(() async {
        final manifest = _manifestIn(source);
        if (await manifest.length() > 8192) {
          throw const FormatException('Invalid backup manifest.');
        }
        final doc = jsonDecode(await manifest.readAsString());
        if (doc is! Map || doc['version'] != 1 || doc['photos'] is! int) {
          throw const FormatException('Unsupported backup.');
        }
        for (final f in _files) {
          final path = p.join(source, f);
          if (await FileSystemEntity.type(path, followLinks: false) !=
              FileSystemEntityType.file) {
            throw const FormatException('Expected both backup databases.');
          }
          final copy = await File(path).copy(p.join(root, f));
          if (await _hash(copy) != doc[f]) {
            throw FormatException('Backup checksum failed: $f');
          }
        }
        _check(root, doc['photos'], restore: true);
      });
      return dest;
    } catch (_) {
      await dest.delete(recursive: true);
      rethrow;
    }
  }
}
