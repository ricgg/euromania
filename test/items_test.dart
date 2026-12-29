import 'package:euromania/items.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  final factory = databaseFactoryFfi;

  // The tables exactly as versions 1 and 2 of the app made them.
  Future<String> old(int version) async {
    final path = '${await factory.getDatabasesPath()}/migration_test_$version.db';
    await factory.deleteDatabase(path);
    final db = await factory.openDatabase(path, options: OpenDatabaseOptions(version: version, onCreate: (db, _) async {
      await db.execute("CREATE TABLE owned(piece TEXT PRIMARY KEY, quantity INTEGER NOT NULL, grade TEXT NOT NULL DEFAULT '', photo TEXT)");
      await db.execute('CREATE TABLE friend(id TEXT PRIMARY KEY, name TEXT NOT NULL, sentAt INTEGER NOT NULL, pieces TEXT NOT NULL)');
      if (version == 2) await db.execute('CREATE TABLE price(piece TEXT PRIMARY KEY, typeId INTEGER NOT NULL, title TEXT NOT NULL, prices TEXT NOT NULL, at INTEGER NOT NULL)');
    }));
    await db.insert('owned', {'piece': 'a', 'quantity': 3, 'grade': 'BU', 'photo': 'x.jpg'});
    await db.insert('owned', {'piece': 'b@D', 'quantity': 1, 'grade': '', 'photo': null});
    await db.insert('owned', {'piece': 'c', 'quantity': 0, 'grade': 'C', 'photo': null});
    if (version == 2) await db.insert('price', {'piece': 'a', 'typeId': 7, 'title': 't', 'prices': '{}', 'at': 1});
    await db.insert('friend', {'id': 'f', 'name': 'Ana', 'sentAt': 1, 'pieces': '{}'});
    await db.close();
    return path;
  }

  for (final version in [1, 2]) {
    test('a collection from version $version keeps every coin, grade and photo', () async {
      final path = await old(version);
      final db = await factory.openDatabase(path, options: OpenDatabaseOptions(version: dbVersion, onUpgrade: migrate));
      final items = [for (final r in await db.query('item', orderBy: 'piece, added')) Item.fromRow(r)];
      expect([for (final i in items) (i.piece, i.grade, i.photos.join())], [('a', 'BU', 'x.jpg'), ('a', 'BU', ''), ('a', 'BU', ''), ('b@D', '', '')]);
      expect((await db.query('owned')).length, 3); expect((await db.query('friend')).single, containsPair('grades', '{}')); expect([for (final r in await db.query('price')) (r['typeId'], r['issueId'])], version == 2 ? [(7, null)] : isEmpty);
      expect([for (final r in await db.query('price_log')) (r['piece'], r['at'])], version == 2 ? [('a', 1)] : isEmpty);
      await db.close(); await factory.deleteDatabase(path);
    });
  }

  test('a new database has every table and an item survives it', () async {
    final db = await factory.openDatabase(inMemoryDatabasePath, options: OpenDatabaseOptions(version: dbVersion, onCreate: (db, v) => migrate(db, 0, v)));
    const i = Item('1', 'a', 5, grade: 'PP', how: 'gift', from: 'Ana', place: 'Roma', when: '2021', note: 'n', photos: ['p', 'q']);
    await db.insert('item', i.toRow());
    expect(Item.fromRow((await db.query('item')).single).toRow(), i.toRow());
    await db.close();
  });
}
