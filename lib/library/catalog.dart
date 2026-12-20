import 'dart:collection';
import 'dart:convert';
import 'dart:ffi' show DynamicLibrary;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/open.dart' as loader;
import 'package:sqlite3/sqlite3.dart';

enum LibrarySection {
  all('All photos'),
  recent('Last import'),
  picks('Picks'),
  rejected('Rejected'),
  edited('Edited'),
  unrated('Unrated');

  const LibrarySection(this.label);
  final String label;
}

enum PhotoSort {
  imported('Date added'),
  taken('Capture date'),
  name('File name'),
  rating('Rating');

  const PhotoSort(this.label);
  final String label;
}

// Recipes can hold thousands of brush samples. Decode only on first use, and
// never expose mutable JSON that could bypass the database or notifications.
class _Json {
  _Json(this.text);
  final String text;
  late final Map<String, dynamic> value =
      jsonDecode(
            text,
            reviver: (_, v) => switch (v) {
              List() => List<dynamic>.unmodifiable(v),
              Map() => Map<String, dynamic>.unmodifiable(v),
              _ => v,
            },
          )
          as Map<String, dynamic>;
}

class Photo {
  Photo._(
    this.id,
    this.path,
    this.thumbnail,
    this._metadata,
    this._recipe,
    this.rating,
    this.flag,
    this.tags,
  );

  final int id;
  final String path, thumbnail;
  final int rating, flag;
  final List<String> tags;
  final _Json _metadata, _recipe;
  Map<String, dynamic> get metadata => _metadata.value;
  Map<String, dynamic> get recipe => _recipe.value;
  String? get digest => metadata['sha256'] as String?;
  bool get edited => _recipe.text != '{}';
  late final String name = p.basename(path);
  late final String _sortName = name.toLowerCase();
  late final String _taken = metadata['taken']?.toString() ?? '';
  late final String _search = [
    path,
    metadata['camera'],
    metadata['lens'],
    _taken,
    ...tags,
  ].whereType<String>().join(' ').toLowerCase();

  bool _term(String term) {
    if (term.startsWith('-') && term.length > 1) {
      return !_positive(term.substring(1));
    }
    return _positive(term);
  }

  bool _positive(String term) {
    final split = term.indexOf(':');
    if (split <= 0 || split == term.length - 1) return _search.contains(term);
    final arg = term.substring(split + 1);
    return switch (term.substring(0, split)) {
      'date' => _taken.startsWith(arg),
      'ext' => p.extension(name).toLowerCase() == '.$arg',
      'iso' => metadata['iso']?.toString() == arg,
      'camera' || 'lens' =>
        metadata[term.substring(0, split)]?.toString().toLowerCase().contains(
              arg,
            ) ??
            false,
      'tag' => tags.contains(arg),
      'folder' => p.dirname(path).toLowerCase().contains(arg),
      _ => _search.contains(term),
    };
  }

  Photo _with({int? rating, int? flag, _Json? recipe, List<String>? tags}) =>
      Photo._(
        id,
        path,
        thumbnail,
        _metadata,
        recipe ?? _recipe,
        rating ?? this.rating,
        flag ?? this.flag,
        tags ?? this.tags,
      );
}

/// Stable ordering with copy-on-write pages. A star or thumbnail change
/// copies one page, never mutates an earlier frame's list or re-sorts a shoot.
class _View extends ListBase<Photo> {
  static const pageSize = 256;
  final List<List<Photo>> _pages;
  final Map<int, int> _positions;
  _View(List<Photo> items)
    : _positions = {for (int i = 0; i < items.length; i++) items[i].id: i},
      _pages = [
        for (int i = 0; i < items.length; i += pageSize)
          items.sublist(i, (i + pageSize).clamp(0, items.length)),
      ];
  _View._(this._positions, this._pages);
  @override
  int get length => _positions.length;
  @override
  set length(int value) => throw UnsupportedError('Read-only view');
  @override
  Photo operator [](int i) {
    RangeError.checkValidIndex(i, this);
    return _pages[i ~/ pageSize][i % pageSize];
  }

  @override
  void operator []=(int i, Photo value) =>
      throw UnsupportedError('Read-only view');
  int position(int? id) => _positions[id] ?? -1;
  _View patch(Iterable<Photo> changes) {
    final pages = [..._pages];
    for (final photo in changes) {
      final i = position(photo.id);
      if (i < 0) continue;
      final j = i ~/ pageSize;
      if (identical(pages[j], _pages[j])) pages[j] = [...pages[j]];
      pages[j][i % pageSize] = photo;
    }
    return _View._(_positions, pages);
  }
}

/// Synchronous local catalog. References the source and cached JPEG; only the
/// SQLite database is written. Public lists and photos are read-only snapshots.
class Catalog extends ChangeNotifier {
  factory Catalog.open(String dbPath) {
    if (Platform.isWindows) {
      loader.open.overrideFor(
        loader.OperatingSystem.windows,
        () => DynamicLibrary.open('winsqlite3.dll'),
      );
    }
    if (dbPath != ':memory:') File(dbPath).parent.createSync(recursive: true);
    final db = sqlite3.open(dbPath);
    try {
      return Catalog._(db);
    } catch (_) {
      db.dispose();
      rethrow;
    }
  }

  Catalog._(this._db) {
    _db.execute('PRAGMA busy_timeout=3000; PRAGMA foreign_keys=ON;');
    if (_db.userVersion > 1) {
      throw StateError('This catalog requires a newer Plus2Stop.');
    }
    _db.execute('PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL;');
    if (_db.userVersion == 0) {
      _db.execute('''
        BEGIN;
        CREATE TABLE photos (
          id INTEGER PRIMARY KEY AUTOINCREMENT, path_key TEXT NOT NULL UNIQUE, path TEXT NOT NULL,
          thumbnail TEXT NOT NULL, metadata TEXT NOT NULL, recipe TEXT NOT NULL DEFAULT '{}',
          rating INTEGER NOT NULL DEFAULT 0 CHECK(rating BETWEEN 0 AND 5),
          flag INTEGER NOT NULL DEFAULT 0 CHECK(flag BETWEEN -1 AND 1),
          tags TEXT NOT NULL DEFAULT '[]'
        );
        CREATE TABLE albums (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE COLLATE NOCASE);
        CREATE TABLE membership (
          album INTEGER NOT NULL REFERENCES albums ON DELETE CASCADE,
          photo INTEGER NOT NULL REFERENCES photos ON DELETE CASCADE,
          PRIMARY KEY(album, photo)
        ) WITHOUT ROWID;
        CREATE TABLE preferences (id INTEGER PRIMARY KEY, state TEXT NOT NULL);
        PRAGMA user_version=1;
        COMMIT;
      ''');
    }
    _db.execute(
      'CREATE TABLE IF NOT EXISTS searches(name TEXT PRIMARY KEY COLLATE NOCASE, state TEXT NOT NULL)',
    );
    for (final row in _db.select(
      'SELECT * FROM searches ORDER BY name COLLATE NOCASE',
    )) {
      _searches[row['name']] = jsonDecode(row['state']);
    }
    for (final row in _db.select('SELECT * FROM photos ORDER BY id')) {
      final id = row['id'] as int;
      _ids[row['path_key']] = id;
      _items[id] = Photo._(
        id,
        row['path'],
        row['thumbnail'],
        _Json(row['metadata']),
        _Json(row['recipe']),
        row['rating'],
        row['flag'],
        List<String>.unmodifiable(jsonDecode(row['tags'])),
      );
    }
    for (final row in _db.select(
      'SELECT id,name FROM albums ORDER BY name COLLATE NOCASE',
    )) {
      _albums[row['id']] = row['name'];
      _members[row['id']] = {};
    }
    for (final row in _db.select('SELECT album,photo FROM membership')) {
      _members[row['album']]!.add(row['photo']);
    }
    _db.execute(
      'CREATE TABLE IF NOT EXISTS import_batch(id INTEGER PRIMARY KEY, ids TEXT NOT NULL)',
    );
    for (final batch in _db.select('SELECT ids FROM import_batch WHERE id=1')) {
      _lastImport.addAll((jsonDecode(batch['ids']) as List).cast<int>());
    }
    // Original catalogs have no edit timestamps. Seed them in import order
    // once. Subsequent edits, including batch paste and sidecar exchange,
    // update recency in the same transaction as the recipe.
    if (_db
        .select(
          "SELECT 1 FROM sqlite_master WHERE type='table' AND name='recent_edits'",
        )
        .isEmpty) {
      _db.execute('''
        BEGIN;
        CREATE TABLE recent_edits (
          sequence INTEGER PRIMARY KEY,
          photo INTEGER UNIQUE NOT NULL REFERENCES photos(id) ON DELETE CASCADE
        );
        INSERT INTO recent_edits(photo) SELECT id FROM photos WHERE recipe != '{}' ORDER BY id;
        CREATE TRIGGER track_edits AFTER UPDATE OF recipe ON photos
        WHEN OLD.recipe != NEW.recipe BEGIN
          DELETE FROM recent_edits WHERE photo=NEW.id;
          INSERT INTO recent_edits(photo) SELECT NEW.id WHERE NEW.recipe != '{}';
        END;
        COMMIT;
      ''');
    }
    final state = _db.select('SELECT state FROM preferences WHERE id=1');
    if (state.isNotEmpty) {
      final prefs = jsonDecode(state.single['state']) as Map<String, dynamic>;
      _section =
          LibrarySection.values.asNameMap()[prefs['section']] ?? _section;
      _sort = PhotoSort.values.asNameMap()[prefs['sort']] ?? _sort;
      _descending = prefs['descending'] ?? _descending;
      _query = prefs['query'] ?? '';
      _minimum = prefs['minimum'] ?? 0;
      _album = _albums.containsKey(prefs['album']) ? prefs['album'] : null;
      _tag = prefs['tag'];
      _active = prefs['active'];
      _tileWidth = prefs['tileWidth'] ?? _tileWidth;
      _fit = prefs['fit'] ?? false;
      _info = prefs['info'];
      _advance = prefs['advance'] ?? false;
    }
    _reconcile();
  }

  final Database _db;
  void snapshot(String destination) =>
      _db.execute('VACUUM INTO ?', [destination]);
  final _searches = <String, Map<String, dynamic>>{};
  Iterable<String> get searches => _searches.keys;
  void saveSearch(String name) {
    final key = name.trim();
    if (key.isEmpty ||
        _searches.keys.any((s) => s.toLowerCase() == key.toLowerCase())) {
      throw ArgumentError('Choose another search name');
    }
    final data = {
      'query': _query,
      'minimum': _minimum,
      'album': _album,
      'tag': _tag,
      'section': _section.name,
      'sort': _sort.name,
      'descending': _descending,
    };
    _db.execute('INSERT INTO searches VALUES(?,?)', [key, jsonEncode(data)]);
    _searches[key] = data;
    notifyListeners();
  }

  void forgetSearch(String key) {
    _db.execute('DELETE FROM searches WHERE name=?', [key]);
    _searches.remove(key);
    notifyListeners();
  }

  bool recallSearch(String name) {
    final s = _searches[name]!;
    if (s['album'] != null && !_albums.containsKey(s['album'])) return false;
    _query = s['query'];
    _minimum = s['minimum'];
    _album = s['album'];
    _tag = s['tag'];
    _section = LibrarySection.values.byName(s['section']);
    _sort = PhotoSort.values.byName(s['sort']);
    _descending = s['descending'];
    _selection.clear();
    _anchor = null;
    _reconcile();
    _notify();
    return true;
  }

  final _lastImport = <int>{};
  void lastImport(Set<int> ids) {
    if (ids.isEmpty) return;
    _db.execute('INSERT OR REPLACE INTO import_batch VALUES(1,?)', [
      jsonEncode(ids.toList()),
    ]);
    _lastImport
      ..clear()
      ..addAll(ids);
    _counts = null;
    if (_section == LibrarySection.recent) {
      _reconcile();
    }
    _notify();
  }

  bool _advance = false;
  bool get advance => _advance;
  void toggleAdvance() {
    _advance = !_advance;
    _notify();
  }

  // Keep a compact session history. Never overwrite unrelated adjustments.
  final _culls = <(bool, int, int?, Map<int, int>)>[];
  bool get canUndoCull => _culls.isNotEmpty;
  bool undoCull() {
    while (_culls.isNotEmpty) {
      final (stars, value, anchor, old) = _culls.removeLast();
      final targets = old.keys
          .where(
            (id) => (stars ? _items[id]?.rating : _items[id]?.flag) == value,
          )
          .toList();
      if (targets.isEmpty) continue;
      _update(
        targets,
        stars ? 'rating' : 'flag',
        (p) => stars ? p._with(rating: old[p.id]) : p._with(flag: old[p.id]),
        (p) => old[p.id]!,
      );
      if (anchor != null && position(anchor) >= 0) select(anchor);
      return true;
    }
    notifyListeners();
    return false;
  }

  void cull(Iterable<int> ids, {int? stars, int? flag}) {
    final targets = ids.toList();
    final old = <int, int>{};
    for (final id in targets) {
      final p = _items[id]!;
      final v = stars != null ? p.rating : p.flag;
      if (v != (stars ?? flag)) old[id] = v;
    }
    if (old.isNotEmpty) {
      if (_culls.length >= 50) _culls.removeAt(0);
      if (old.length > 5000) _culls.clear();
      _culls.add((stars != null, stars ?? flag!, _active, old));
    }
    final index = position(_active);
    final next =
        _advance &&
            targets.length == 1 &&
            targets.first == _active &&
            index >= 0 &&
            index + 1 < visible.length
        ? visible[index + 1].id
        : null;
    if (stars != null) {
      rateMany(targets, stars);
    } else {
      flagMany(targets, flag!);
    }
    // If a filter already selected a replacement, never skip a second photo.
    if (next != null && _active == targets.first && position(next) >= 0) {
      select(next);
    }
  }

  final _items = <int, Photo>{};
  final _ids = <String, int>{};
  final _albums = <int, String>{};
  final _members = <int, Set<int>>{};
  final _selection = <int>{};
  int? _active, _anchor, _album;
  String? _tag;
  String _query = '';
  int _minimum = 0;
  LibrarySection _section = LibrarySection.all;
  PhotoSort _sort = PhotoSort.imported;
  bool _descending = true, _fit = false;
  bool? _info;
  double _tileWidth = 330;

  List<Photo>? _photos;
  _View? _visible;
  Map<String, int>? _tagCounts;
  Map<LibrarySection, int>? _counts;
  bool get isEmpty => _items.isEmpty;
  List<Photo> get recentImports =>
      _recent('SELECT id FROM photos ORDER BY id DESC LIMIT 24');
  List<Photo> get recentEdits => _recent(
    'SELECT photo AS id FROM recent_edits ORDER BY sequence DESC LIMIT 24',
  );
  List<Photo> _recent(String query) => [
    for (final row in _db.select(query))
      if (_items[row['id']] case final Photo item) item,
  ];
  List<Photo> get photos => _photos ??= List.unmodifiable(_items.values);
  _View get _snapshot => _visible ??= _filter();
  List<Photo> get visible => _snapshot;
  int position(int? id) => _snapshot.position(id);
  Photo? get current => _items[_active];
  List<Photo> get selected =>
      List.unmodifiable(_selection.map((id) => _items[id]!));
  int get selectionCount => _selection.length;
  bool isSelected(int id) => _selection.contains(id);
  Map<int, String> get albums => Map.unmodifiable(_albums);
  int albumSize(int id) => _members[id]!.length;
  int? get album => _album;
  String? get tag => _tag;
  LibrarySection get section => _section;
  String get title => _albums[_album] ?? _tag ?? _section.label;
  String get query => _query;
  int get minimum => _minimum;
  PhotoSort get sort => _sort;
  bool get descending => _descending;
  bool get fit => _fit;
  double get tileWidth => _tileWidth;
  bool? get showInfo => _info;

  Map<String, int> get tagCounts {
    if (_tagCounts == null) {
      final counts = <String, int>{};
      for (final photo in _items.values) {
        for (final t in photo.tags) {
          counts[t] = (counts[t] ?? 0) + 1;
        }
      }
      _tagCounts = Map.unmodifiable({
        for (final t in counts.keys.toList()..sort()) t: counts[t]!,
      });
    }
    return _tagCounts!;
  }

  int count(LibrarySection section) {
    _counts ??= {
      for (final s in LibrarySection.values)
        s: _items.values.where((p) => _matches(p, s)).length,
    };
    return _counts![section]!;
  }

  bool _matches(Photo photo, LibrarySection section) => switch (section) {
    LibrarySection.all => true,
    LibrarySection.recent => _lastImport.contains(photo.id),
    LibrarySection.picks => photo.flag == 1,
    LibrarySection.rejected => photo.flag == -1,
    LibrarySection.edited => photo.edited,
    LibrarySection.unrated => photo.rating == 0,
  };

  _View _filter() {
    final terms = _query.trim().toLowerCase().split(RegExp(r'\s+'))..remove('');
    final result = _items.values
        .where(
          (photo) =>
              _matches(photo, _section) &&
              photo.rating >= _minimum &&
              (_album == null || _members[_album]!.contains(photo.id)) &&
              (_tag == null || photo.tags.contains(_tag)) &&
              terms.every(photo._term),
        )
        .toList();
    if (_sort == PhotoSort.imported) {
      return _View(_descending ? result.reversed.toList() : result);
    }
    result.sort((a, b) {
      if (_sort == PhotoSort.taken && a._taken.isEmpty != b._taken.isEmpty) {
        return a._taken.isEmpty ? 1 : -1;
      }
      final order = switch (_sort) {
        PhotoSort.name => a._sortName.compareTo(b._sortName),
        PhotoSort.rating => a.rating.compareTo(b.rating),
        PhotoSort.taken => a._taken.compareTo(b._taken),
        PhotoSort.imported => 0,
      };
      return order == 0
          ? a.id.compareTo(b.id)
          : _descending
          ? -order
          : order;
    });
    return _View(result);
  }

  void _persist() {
    _db.execute('INSERT OR REPLACE INTO preferences(id,state) VALUES (1,?)', [
      jsonEncode({
        'section': _section.name,
        'album': _album,
        'tag': _tag,
        'query': _query,
        'minimum': _minimum,
        'active': _active,
        'sort': _sort.name,
        'descending': _descending,
        'tileWidth': _tileWidth,
        'fit': _fit,
        'info': _info,
        'advance': _advance,
      }),
    ]);
  }

  void _notify() {
    _persist();
    notifyListeners();
  }

  // Never carry a hidden selection into batch operations. When culling the
  // current item out of a filter, stay at its position instead of jumping up.
  void _reconcile({int fallback = 0}) {
    _visible = null;
    _selection.removeWhere((id) => position(id) < 0);
    if (position(_active) < 0) {
      _active =
          _selection.lastOrNull ??
          (visible.isEmpty
              ? null
              : visible[fallback.clamp(0, visible.length - 1)].id);
    }
    if (_active != null) _selection.add(_active!);
    if (position(_anchor) < 0) _anchor = _active;
  }

  void setLayout({double? tileWidth, bool? fit, bool? showInfo}) {
    _tileWidth = tileWidth?.clamp(140, 340) ?? _tileWidth;
    _fit = fit ?? _fit;
    _info = showInfo ?? _info;
    _notify();
  }

  void browse({
    LibrarySection section = LibrarySection.all,
    int? album,
    String? tag,
  }) {
    if (album != null && !_albums.containsKey(album)) {
      throw ArgumentError.value(album);
    }
    _section = section;
    _album = album;
    _tag = tag;
    _query = '';
    _minimum = 0;
    _selection.clear();
    _anchor = null;
    _reconcile();
    _notify();
  }

  void filter({String? query, int? minimum}) {
    _query = query ?? _query;
    _minimum = minimum?.clamp(0, 5) ?? _minimum;
    _reconcile();
    _notify();
  }

  void orderBy(PhotoSort sort, {bool? descending}) {
    _sort = sort;
    _descending = descending ?? (sort != PhotoSort.name);
    _visible = null;
    _notify();
  }

  void select(int id) {
    if (!_items.containsKey(id)) return;
    if (position(id) < 0) {
      _album = null;
      _tag = null;
      _section = LibrarySection.all;
      _minimum = 0;
      _query = '';
      _visible = null;
    }
    _selection
      ..clear()
      ..add(id);
    _active = _anchor = id;
    _notify();
  }

  void toggle(int id) {
    if (position(id) < 0) return;
    if (_selection.contains(id)) {
      if (_selection.length == 1) return;
      _selection.remove(id);
      if (_active == id) _active = _selection.last;
    } else {
      _selection.add(id);
      _active = id;
    }
    _anchor = _active;
    _notify();
  }

  void selectRange(int id, {bool additive = false}) {
    final start = position(_anchor);
    final end = position(id);
    if (start < 0 || end < 0) return;
    if (!additive) _selection.clear();
    for (int i = start; ; i += start < end ? 1 : -1) {
      _selection.add(visible[i].id);
      if (i == end) break;
    }
    _active = id;
    _notify();
  }

  void selectAll() {
    _selection.addAll(visible.map((p) => p.id));
    notifyListeners();
  }

  Photo add(String path, String thumbnail, Map<String, dynamic> metadata) {
    final key = p.canonicalize(path);
    final json = _Json(jsonEncode(metadata));
    final old = _items[_ids[key]];
    if (old?.digest != null && old!.digest != metadata['sha256']) {
      throw const FormatException('Original bytes differ from the catalog.');
    }
    if (old == null) {
      _db.execute(
        'INSERT INTO photos(path_key,path,thumbnail,metadata) VALUES(?,?,?,?)',
        [key, path, thumbnail, json.text],
      );
    } else {
      _db.execute(
        'UPDATE photos SET path=?,thumbnail=?,metadata=? WHERE id=?',
        [path, thumbnail, json.text, old.id],
      );
    }
    final id = old?.id ?? _db.lastInsertRowId;
    final photo = Photo._(
      id,
      path,
      thumbnail,
      json,
      old?._recipe ?? _Json('{}'),
      old?.rating ?? 0,
      old?.flag ?? 0,
      old?.tags ?? const [],
    );
    _ids[key] = id;
    _items[id] = photo;
    _photos = _visible = null;
    _counts = null;
    // Keep appending cheap during imports: rebuild the view lazily next frame.
    if (old != null || _active == null) {
      _reconcile();
      _persist();
    }
    notifyListeners();
    return photo;
  }

  Photo? byId(int id) => _items[id];
  Photo? byPath(String path) => _items[_ids[p.canonicalize(path)]];

  /// The old record carries every edit, version, album and rating. Repoint it
  /// only after a successful decode, never by removing/re-importing the photo.
  Photo relink(
    int id,
    String path,
    String thumbnail,
    Map<String, dynamic> metadata,
  ) {
    final item = _items[id];
    if (item == null) throw StateError('Photo is no longer in the catalog.');
    final key = p.canonicalize(path);
    if (_ids.containsKey(key) && _ids[key] != id) {
      throw StateError('This file already belongs to another photo.');
    }
    if (item.digest != null && item.digest != metadata['sha256']) {
      throw const FormatException('This is not the catalog original.');
    }
    final info = _Json(jsonEncode(metadata));
    _db.execute(
      'UPDATE photos SET path_key=?,path=?,thumbnail=?,metadata=? WHERE id=?',
      [key, path, thumbnail, info.text, id],
    );
    _ids.remove(p.canonicalize(item.path));
    _ids[key] = id;
    final replacement = Photo._(
      id,
      path,
      thumbnail,
      info,
      item._recipe,
      item.rating,
      item.flag,
      item.tags,
    );
    _items[id] = replacement;
    _photos = _visible = null;
    if (_active == id) {
      select(id);
    } else {
      _reconcile();
      _notify();
    }
    return replacement;
  }

  /// Restore exchanged settings together so filters never see a half-applied photo.
  Photo restoreSettings(int id, Map<String, dynamic> data) {
    final old = _items[id]!;
    final tags = List<String>.unmodifiable(data['tags']);
    final next = old._with(
      recipe: _Json(jsonEncode(data['recipe'])),
      rating: data['rating'],
      flag: data['flag'],
      tags: tags,
    );
    final fallback = position(_active);
    _db.execute(
      'UPDATE photos SET recipe=?,rating=?,flag=?,tags=? WHERE id=?',
      [next._recipe.text, next.rating, next.flag, jsonEncode(tags), id],
    );
    _items[id] = next;
    _photos = null;
    _tagCounts = null;
    _counts = null;
    _reconcile(fallback: fallback);
    _notify();
    return next;
  }

  void saveEach(Map<int, Map<String, dynamic>> recipes) {
    _update(
      recipes.keys,
      'recipe',
      (photo) => photo._with(recipe: _Json(jsonEncode(recipes[photo.id]!))),
      (photo) => photo._recipe.text,
    );
  }

  void updateThumbnail(int id, String path) {
    final old = _items[id];
    // A background render may finish after removal from the catalog.
    if (old == null) return;
    _db.execute('UPDATE photos SET thumbnail=? WHERE id=?', [path, id]);
    _items[id] = Photo._(
      id,
      old.path,
      path,
      old._metadata,
      old._recipe,
      old.rating,
      old.flag,
      old.tags,
    );
    _photos = null;
    _visible = _visible?.patch([_items[id]!]);
    notifyListeners();
  }

  void removeFromCatalog(Iterable<int> ids) {
    final removed = ids.toSet();
    final index = position(_active);
    _batch('DELETE FROM photos WHERE id=?', removed.map((id) => [id]));
    for (final id in removed) {
      _items.remove(id);
    }
    _ids.removeWhere((_, id) => removed.contains(id));
    for (final members in _members.values) {
      members.removeAll(removed);
    }
    _photos = null;
    _counts = null;
    _tagCounts = null;
    _reconcile(fallback: index);
    _notify();
  }

  void saveRecipe(int id, Map<String, dynamic> recipe) =>
      saveRecipes([id], recipe);
  void saveRecipes(Iterable<int> ids, Map<String, dynamic> recipe) {
    final json = _Json(jsonEncode(recipe));
    _update(ids, 'recipe', (p) => p._with(recipe: json), (_) => json.text);
  }

  void rate(int id, int stars) => rateMany([id], stars);
  void rateMany(Iterable<int> ids, int stars) {
    RangeError.checkValueInInterval(stars, 0, 5);
    _update(ids, 'rating', (p) => p._with(rating: stars), (_) => stars);
  }

  void flag(int id, int flag) => flagMany([id], flag);
  void flagMany(Iterable<int> ids, int flag) {
    RangeError.checkValueInInterval(flag, -1, 1);
    _update(ids, 'flag', (p) => p._with(flag: flag), (_) => flag);
  }

  void tagMany(Iterable<int> ids, String tag, {bool remove = false}) {
    final name = tag.trim().toLowerCase();
    if (name.isEmpty) throw ArgumentError.value(tag);
    _update(ids, 'tags', (photo) {
      final tags = photo.tags.toSet();
      remove ? tags.remove(name) : tags.add(name);
      return photo._with(tags: List.unmodifiable(tags.toList()..sort()));
    }, (p) => jsonEncode(p.tags));
  }

  void _update(
    Iterable<int> ids,
    String column,
    Photo Function(Photo) change,
    Object Function(Photo) value,
  ) {
    final changed = <int, Photo>{};
    for (final id in ids) {
      final photo = _items[id];
      if (photo == null) throw ArgumentError.value(id);
      changed[id] = change(photo);
    }
    if (changed.isEmpty) return;
    final fallback = _visible?.position(_active) ?? 0;
    _batch(
      'UPDATE photos SET $column=? WHERE id=?',
      changed.values.map((p) => [value(p), p.id]),
    );
    final counts = _counts;
    if (counts != null) {
      for (final next in changed.values) {
        final old = _items[next.id]!;
        for (final s in LibrarySection.values) {
          final was = _matches(old, s), isNow = _matches(next, s);
          if (was != isNow) counts[s] = counts[s]! + (isNow ? 1 : -1);
        }
      }
    }
    _items.addAll(changed);
    _photos = null;
    if (column == 'tags') _tagCounts = null;
    final stable = switch (column) {
      'recipe' => _section != LibrarySection.edited,
      'rating' =>
        _section != LibrarySection.unrated &&
            _minimum == 0 &&
            _sort != PhotoSort.rating,
      'flag' =>
        _section != LibrarySection.picks && _section != LibrarySection.rejected,
      'tags' => _tag == null && _query.isEmpty,
      _ => false,
    };
    if (stable) {
      _visible = _visible?.patch(changed.values);
    } else {
      final before = _active;
      _reconcile(fallback: fallback);
      if (_active != before) _persist();
    }
    notifyListeners();
  }

  void _batch(String sql, Iterable<List<Object>> rows) {
    final stmt = _db.prepare(sql);
    try {
      _db.execute('BEGIN IMMEDIATE');
      try {
        for (final row in rows) {
          stmt.execute(row);
        }
        _db.execute('COMMIT');
      } catch (_) {
        _db.execute('ROLLBACK');
        rethrow;
      }
    } finally {
      stmt.dispose();
    }
  }

  String _albumName(String raw, {int? except}) {
    final name = raw.trim();
    if (name.isEmpty ||
        _albums.entries.any(
          (e) => e.key != except && e.value.toLowerCase() == name.toLowerCase(),
        )) {
      throw ArgumentError.value(raw, 'name', 'Choose a unique album name');
    }
    return name;
  }

  int createAlbum(String name) {
    final clean = _albumName(name);
    _db.execute('INSERT INTO albums(name) VALUES(?)', [clean]);
    final id = _db.lastInsertRowId;
    _albums[id] = clean;
    _members[id] = {};
    notifyListeners();
    return id;
  }

  void renameAlbum(int id, String name) {
    if (!_albums.containsKey(id)) throw ArgumentError.value(id);
    final clean = _albumName(name, except: id);
    _db.execute('UPDATE albums SET name=? WHERE id=?', [clean, id]);
    _albums[id] = clean;
    notifyListeners();
  }

  void deleteAlbum(int id) {
    _db.execute('DELETE FROM albums WHERE id=?', [id]);
    _albums.remove(id);
    _members.remove(id);
    if (id == _album) {
      browse();
    } else {
      notifyListeners();
    }
  }

  void setMembership(int album, Iterable<int> ids, {bool remove = false}) {
    final members = _members[album];
    if (members == null) throw ArgumentError.value(album);
    final affected = ids.toSet();
    final fallback = _visible?.position(_active) ?? 0;
    _batch(
      remove
          ? 'DELETE FROM membership WHERE album=? AND photo=?'
          : 'INSERT OR IGNORE INTO membership(album,photo) VALUES(?,?)',
      affected.map((id) => [album, id]),
    );
    remove ? members.removeAll(affected) : members.addAll(affected);
    if (album == _album) {
      _reconcile(fallback: fallback);
      _persist();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _db.dispose();
    super.dispose();
  }
}
