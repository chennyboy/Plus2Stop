import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'edits.dart';
import 'library/catalog.dart';

/// Explicit exchange: the catalog never writes to an original's directory
/// during import or editing. The whole source digest makes renames portable.
class Sidecar {
  final File file;
  final String source;
  final String? revision;
  final Recipe? data, backup;
  final String? error;
  Sidecar._(
    this.file,
    this.source,
    this.revision,
    this.data,
    this.backup,
    this.error,
  );

  static Recipe capture(Photo photo) => {
    'recipe': photo.recipe,
    'rating': photo.rating,
    'flag': photo.flag,
    'tags': photo.tags,
  };
  static File beside(Photo photo) {
    // Keep a legacy snapshot and its previous revision on one conflict chain.
    final current = File('${photo.path}.plus2stop.json');
    final legacy = File('${photo.path}.lumaforge.json');
    bool present(File f) => [f.path, '${f.path}.bak'].any(
      (path) =>
          FileSystemEntity.typeSync(path, followLinks: false) !=
          FileSystemEntityType.notFound,
    );
    return !present(current) && present(legacy) ? legacy : current;
  }

  static const _limit = 1048576;
  static Future<List<int>?> _read(File file) async {
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) return null;
    if (type != FileSystemEntityType.file || await file.length() > _limit) {
      throw const FormatException('Expected a regular sidecar up to 1 MiB.');
    }
    final bytes = await file.readAsBytes();
    if (bytes.length > _limit) {
      throw const FormatException('Sidecar is too large.');
    }
    return bytes;
  }

  static String? _digest(List<int>? bytes) =>
      bytes == null ? null : sha256.convert(bytes).toString();
  static Future<String> _identity(String path) => Isolate.run(
    () async => (await sha256.bind(File(path).openRead()).single).toString(),
  );
  static Future<Sidecar> inspect(Photo photo) async {
    if (photo.digest == null) {
      throw const FormatException(
        'Confirm this original in Catalog care first.',
      );
    }
    final file = beside(photo);
    final source = await _identity(photo.path);
    if (source != photo.digest) {
      throw const FormatException(
        'Original bytes differ from the catalog. Locate the matching original.',
      );
    }
    final bytes = await _read(file);
    Recipe? data, backup;
    String? error;
    if (bytes != null) {
      try {
        data = _decode(bytes, source);
      } on FormatException catch (e) {
        error = e.message;
      }
    }
    try {
      final old = await _read(File('${file.path}.bak'));
      if (old != null) backup = _decode(old, source);
    } on FormatException {
      /* A broken backup cannot displace a valid primary. */
    }
    return Sidecar._(file, source, _digest(bytes), data, backup, error);
  }

  static Recipe _decode(List<int> bytes, String source) {
    final doc = jsonDecode(utf8.decode(bytes));
    if (doc is! Recipe ||
        !const {'Plus2Stop', 'LumaForge'}.contains(doc['format']) ||
        doc['version'] != 1) {
      throw const FormatException('Unsupported sidecar format or version.');
    }
    if (doc['source'] != source) {
      throw const FormatException(
        'This sidecar belongs to different original bytes.',
      );
    }
    final data = doc['settings'];
    if (data is! Recipe) {
      throw const FormatException('Missing settings.');
    }
    validate(data);
    if (_digest(utf8.encode(jsonEncode(data))) != doc['checksum']) {
      throw const FormatException('Incomplete or altered sidecar.');
    }
    return data;
  }

  static void validate(Recipe data) {
    void check(bool ok) {
      if (!ok) throw const FormatException('Invalid photo settings.');
    }

    bool bounded(dynamic n, [num a = 0, num b = 1]) =>
        n is num && n.isFinite && n >= a && n <= b;
    bool integer(dynamic n, int a, int b) => n is int && bounded(n, a, b);
    bool vector(dynamic a, int length, [int min = 0, int max = 1]) =>
        a is List && a.length == length && a.every((v) => bounded(v, min, max));
    check(integer(data['rating'], 0, 5) && integer(data['flag'], -1, 1));
    final tags = data['tags'];
    check(
      tags is List &&
          tags.length <= 4096 &&
          tags.every((v) => v is String && v.isNotEmpty && v.length <= 512),
    );
    final r = data['recipe'];
    check(r is Recipe && data.length == 4);
    int points = 0;
    void recipe(Recipe settings, {bool layer = false}) {
      for (final entry in settings.entries) {
        final v = entry.value;
        if (layer) check(!local.contains(entry.key));
        switch (entry.key) {
          case 'look':
            check(
              !layer &&
                  v is Recipe &&
                  v.length == 5 &&
                  v['version'] == 1 &&
                  v['version'] is int &&
                  v['id'] is String &&
                  v['id'].isNotEmpty &&
                  v['id'].length <= 1024 &&
                  v['name'] is String &&
                  v['name'].isNotEmpty &&
                  v['name'].length <= 512 &&
                  bounded(v['amount'], 0, 100) &&
                  v['settings'] is Recipe,
            );
            recipe(v['settings'], layer: true);
          case 'mono':
            check(layer && vector(v, 3, 0, 100) && v[0] + v[1] + v[2] == 100);
          case 'turns':
            check(integer(v, 0, 3));
          case 'flip':
            check(integer(v, 0, 1));
          case 'crop':
            check(vector(v, 4) && v[2] > v[0] && v[3] > v[1]);
          case 'curve' || 'red' || 'green' || 'blue':
            check(
              v is List &&
                  v.length >= 2 &&
                  v.length <= 1024 &&
                  v.every((pt) => vector(pt, 2)),
            );
          case 'hue' || 'sat' || 'lum':
            check(vector(v, 8, -100, 100));
          case 'masks':
            check(v is List && v.length <= 256);
            for (final m in v as List) {
              check(
                m is Recipe &&
                    const {'brush', 'linear', 'radial'}.contains(m['type']),
              );
              final pts = m['points'] ?? [];
              check(pts is List && pts.every((pt) => vector(pt, 2)));
              points += (pts as List).length;
              check(points <= 32768);
              for (final field in (m as Recipe).entries) {
                final n = field.value;
                switch (field.key) {
                  case 'points' || 'type':
                    break;
                  case 'breaks':
                    check(
                      n is List &&
                          n.every((i) => integer(i, 0, pts.length - 1)),
                    );
                  case 'invert':
                    check(n is bool);
                  case 'x' || 'y' || 'x2' || 'y2' || 'radius' || 'feather':
                    check(bounded(n));
                  case 'temperature' || 'saturation':
                    check(bounded(n, -100, 100));
                  case 'exposure':
                    check(bounded(n, -5, 5));
                  default:
                    check(false);
                }
              }
            }
          case 'exposure':
            check(bounded(v, -5, 5));
          case 'angle':
            check(bounded(v, -45, 45));
          case 'distortion' || 'vertical' || 'horizontal':
            check(bounded(v, -100, 100));
          case 'chroma' ||
              'rolloff' ||
              'zoom' ||
              'sharpen' ||
              'denoise' ||
              'grain':
            check(bounded(v, 0, 100));
          case 'temperature' ||
              'tint' ||
              'vibrance' ||
              'saturation' ||
              'contrast' ||
              'highlights' ||
              'shadows' ||
              'whites' ||
              'blacks' ||
              'clarity' ||
              'vignette':
            check(bounded(v, -100, 100));
          default:
            check(false);
        }
      }
    }

    recipe(r as Recipe);
    check(utf8.encode(jsonEncode(r)).length < 1000000);
  }

  Future<void> write(Photo photo, {bool replace = false}) async {
    if (error != null || revision != null && !replace) {
      throw StateError('Sidecar already exists. Review it before replacing.');
    }
    final settings = capture(photo);
    validate(settings);
    final bytes = utf8.encode(
      jsonEncode({
        'format': file.path.endsWith('.lumaforge.json')
            ? 'LumaForge'
            : 'Plus2Stop',
        'version': 1,
        'source': source,
        'settings': settings,
        'checksum': _digest(utf8.encode(jsonEncode(settings))),
      }),
    );
    if (photo.digest != source ||
        bytes.length > _limit ||
        !p.equals(file.path, beside(photo).path) ||
        await _identity(photo.path) != source) {
      throw StateError('Source changed or settings too large.');
    }
    final stage = await file.parent.createTemp('.plus2stop-');
    final lock = File('${file.path}.lock');
    var locked = false;
    try {
      final temp = await File(
        p.join(stage.path, 'new'),
      ).writeAsBytes(bytes, flush: true);
      await lock.create(exclusive: true);
      locked = true;
      final current = await _read(file);
      if (_digest(current) != revision) {
        throw StateError('Sidecar changed on disk. Reopen to review.');
      }
      if (current != null) {
        final previous = File('${file.path}.bak');
        final existing = await _read(previous);
        if (existing != null) _decode(existing, source);
        final copy = await File(
          p.join(stage.path, 'old'),
        ).writeAsBytes(current, flush: true);
        await copy.rename(previous.path);
      }
      if (_digest(await _read(file)) != revision) {
        throw StateError('Sidecar changed on disk. Reopen to review.');
      }
      await temp.rename(file.path);
    } finally {
      if (locked) await lock.delete();
      await stage.delete(recursive: true);
    }
  }
}
