import 'package:sqflite/sqflite.dart';

/// Favorites and recent files in SQLite, cached for quick reading.
class Store {
  static late Database db;
  static final _c = <String, List<String>>{'fav': [], 'recent': []};

  static Future<void> init() async {
    db = await openDatabase('${await getDatabasesPath()}/files.db', version: 1,
        onCreate: (d, _) => d.execute('CREATE TABLE items(kind TEXT, path TEXT, at INTEGER, PRIMARY KEY(kind, path))'));
    for (final r in await db.query('items', orderBy: 'at DESC')) {
      _c[r['kind']]!.add(r['path'] as String);
    }
  }

  static List<String> list(String k) => List.of(_c[k]!);

  static Future<void> add(String k, String p) async {
    _c[k]!..remove(p)..insert(0, p);
    await db.insert('items', {'kind': k, 'path': p, 'at': DateTime.now().millisecondsSinceEpoch},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<void> remove(String k, String p) async {
    _c[k]!.remove(p);
    await db.delete('items', where: 'kind = ? AND path = ?', whereArgs: [k, p]);
  }
}
