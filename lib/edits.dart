import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'looks/catalog.dart';
import 'package:sqlite3/open.dart';
import 'package:sqlite3/sqlite3.dart';

typedef Recipe = Map<String, dynamic>;
const optics = {'angle', 'vertical', 'horizontal', 'distortion', 'zoom'};
const geometry = {'crop', 'turns', 'flip', ...optics};
const local = {'masks', ...geometry};
Recipe only(Recipe recipe, Set<String> keys) =>
    Map.fromEntries(recipe.entries.where((e) => keys.contains(e.key)));
Recipe globalStyle(Recipe recipe) =>
    Map.fromEntries(recipe.entries.where((e) => !local.contains(e.key)));

// Manual controls remain at the root. Replacing the creative layer never
// folds the previous treatment into the new one, even after further edits.
Recipe removeLook(Recipe base) => Recipe.of(base)..remove('look');
Recipe previewLook(Recipe base, LookDefinition candidate, [num? amount]) => {
  ...base,
  'look': candidate.snapshot(amount),
};
Recipe applyLook(Recipe base, LookDefinition candidate, [num? amount]) =>
    previewLook(base, candidate, amount);
Recipe setAmount(Recipe base, num amount) => {
  ...base,
  'look': {...base['look'] as Recipe, 'amount': amount.clamp(0, 100)},
};

class Checkpoint {
  final String name;
  final Recipe recipe;
  const Checkpoint(this.name, this.recipe);
}

/// The catalog's current recipe is authoritative. If a process terminates between
/// the two writes, reopening adds the recovered state rather than losing edits.
class EditBook {
  final Database db;
  EditBook(this.db) {
    db.execute(
      '''CREATE TABLE IF NOT EXISTS snapshots(photo INTEGER, position INTEGER, label TEXT NOT NULL, recipe TEXT NOT NULL, PRIMARY KEY(photo,position));
    CREATE TABLE IF NOT EXISTS styles(name TEXT PRIMARY KEY, recipe TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS look_preferences(key TEXT PRIMARY KEY, value TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS versions(photo INTEGER, name TEXT, recipe TEXT NOT NULL, PRIMARY KEY(photo,name));''',
    );
  }
  factory EditBook.open(String path) {
    if (Platform.isWindows) {
      open.overrideFor(
        OperatingSystem.windows,
        () => DynamicLibrary.open('winsqlite3.dll'),
      );
    }
    return EditBook(sqlite3.open(path));
  }
  void dispose() => db.dispose();
  List<Checkpoint> _list(String sql, [List<Object?> args = const []]) => [
    for (final row in db.select(sql, args))
      Checkpoint(row['label'], jsonDecode(row['recipe'])),
  ];
  int stylesRevision = 0;
  List<Checkpoint> get styles => _list(
    'SELECT name AS label, recipe FROM styles ORDER BY name COLLATE NOCASE',
  );
  List<LookDefinition> get customLooks => [
    for (final style in styles) LookDefinition.saved(style.name, style.recipe),
  ];
  List<String> _preference(String key) {
    final row = db.select('SELECT value FROM look_preferences WHERE key=?', [
      key,
    ]);
    return row.isEmpty ? [] : List<String>.from(jsonDecode(row.first['value']));
  }

  void _store(String key, Iterable<String> ids) => db.execute(
    'INSERT OR REPLACE INTO look_preferences VALUES(?,?)',
    [key, jsonEncode(ids.toList())],
  );
  String get lastGroup => _preference('group').firstOrNull ?? mono;
  set lastGroup(String group) => _store('group', [group]);
  List<String> get recentIds => _preference('recent');
  List<String> get favoriteIds => _preference('stars');
  void used(String id) =>
      _store('recent', [id, ...recentIds.where((e) => e != id)].take(16));
  void star(String id) {
    final ids = favoriteIds;
    if (!ids.remove(id)) ids.add(id);
    _store('stars', ids);
  }

  List<Checkpoint> versions(int id) => _list(
    'SELECT name AS label, recipe FROM versions WHERE photo=? ORDER BY rowid DESC',
    [id],
  );
  void save(int? id, String name, Recipe data) {
    if (id == null) {
      name = name.trim();
      if (name.isEmpty ||
          styles.any((e) => e.name.toLowerCase() == name.toLowerCase())) {
        throw StateError('Choose a different look name');
      }
      // Save a variant of the treatment, not this photo's camera corrections.
      final style = data.containsKey('look')
          ? only(data, {'look'})
          : globalStyle(data);
      db.execute('INSERT INTO styles VALUES(?,?)', [name, jsonEncode(style)]);
      stylesRevision++;
    } else {
      db.execute('INSERT OR REPLACE INTO versions VALUES(?,?,?)', [
        id,
        name,
        jsonEncode(data),
      ]);
    }
  }

  void remove(int? id, String name) {
    if (id == null) {
      final id = 'user:$name';
      _store('recent', recentIds.where((e) => e != id));
      _store('stars', favoriteIds.where((e) => e != id));
      db.execute('DELETE FROM styles WHERE name=?', [name]);
      stylesRevision++;
    } else {
      db.execute('DELETE FROM versions WHERE name=? AND photo=?', [name, id]);
    }
  }

  List<Checkpoint> history(int id) => _list(
    'SELECT label,recipe FROM snapshots WHERE photo=? ORDER BY position',
    [id],
  );
  bool _batching = false;
  void batch(void Function() write) {
    if (_batching) {
      write();
      return;
    }
    db.execute('BEGIN IMMEDIATE');
    _batching = true;
    try {
      write();
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    } finally {
      _batching = false;
    }
  }

  void append(int id, int index, Checkpoint entry) => batch(() {
    db.execute('DELETE FROM snapshots WHERE photo=? AND position>=?', [
      id,
      index,
    ]);
    db.execute('INSERT INTO snapshots VALUES(?,?,?,?)', [
      id,
      index,
      entry.name,
      jsonEncode(entry.recipe),
    ]);
  });
}

class History {
  final int id;
  final EditBook book;
  final List<Checkpoint> entries;
  int index = 0;
  History(this.book, this.id, Recipe current) : entries = book.history(id) {
    if (entries.isEmpty) {
      add('Original', {});
    }
    index = entries.lastIndexWhere(
      (e) => jsonEncode(e.recipe) == jsonEncode(current),
    );
    if (index < 0) {
      index = entries.length - 1;
      add('Saved settings', current);
    }
  }
  Recipe get value => entries[index].recipe;
  bool get canUndo => index > 0;
  bool get canRedo => index < entries.length - 1;
  bool add(String name, Recipe data) {
    if (entries.isNotEmpty && jsonEncode(value) == jsonEncode(data)) {
      return false;
    }
    final next = entries.isEmpty ? 0 : index + 1;
    final entry = Checkpoint(name, data);
    book.append(id, next, entry);
    entries.removeRange(next, entries.length);
    entries.add(entry);
    index = next;
    return true;
  }
}
