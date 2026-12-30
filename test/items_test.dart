import 'package:euromania/items.dart';
import 'package:euromania/own.dart';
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

  test('amounts are read as people write them', () {
    expect([for (final x in ['12', '12,50', '12.5', '1.234,5', '1,234.50', '1.234', '1.234.567', '0,125', ' 3 € ', '', 'doce', '-3', ',5']) parseAmount(x)], [12, 12.5, 12.5, 1234.5, 1234.5, 1234, 1234567, 0.125, 3, null, null, null, null]);
  });

  test('the number of Numista is read from what people paste', () {
    for (final x in ['306975', ' N# 306975 ', 'n#306975', 'https://en.numista.com/306975', 'https://es.numista.com/catalogue/pieces306975.html']) { expect(parseNumista(x), 306975, reason: x); }
    for (final x in ['', 'abc', '12 euros', 'https://en.numista.com/', '0', '306975 1']) { expect(parseNumista(x), isNull, reason: x); }
  });

  test('own coins are put in order, those without a year last', () {
    OwnCoin c(String n, int at, String y, [double? v]) => OwnCoin(n, 'c', at, n, year: y, value: v);
    final l = [c('b', 1, '1957 (*75)', 3), c('Á', 2, ''), c('c', 3, '1870', 9)];
    expect([for (final o in OwnOrder.values) sorted(l, o).map((x) => x.name).join()], ['cÁb', 'cbÁ', 'Ábc', 'cbÁ']);
  });

  test('a new database has every table and an item survives it', () async {
    final db = await factory.openDatabase(inMemoryDatabasePath, options: OpenDatabaseOptions(version: dbVersion, onCreate: (db, v) => migrate(db, 0, v)));
    const i = Item('1', 'a', 5, grade: 'PP', how: 'gift', from: 'Ana', place: 'Roma', when: '2021', note: 'n', photos: ['p', 'q']);
    const own = OwnCoin('2', 'c', 6, '100 pesetas', country: 'España', year: '1966', metal: 'silver', grade: 'BU', count: 0, value: 12.5, photos: ['z'], numista: 7611);
    await db.insert('own_coin', own.toRow()); await db.insert('own_collection', const OwnCollection('c', 'Plata', 1).toRow());
    expect(OwnCoin.fromRow((await db.query('own_coin')).single).toRow(), own.toRow()); expect(OwnCollection.fromRow((await db.query('own_collection')).single).name, 'Plata');
    await db.insert('item', i.toRow());
    expect(Item.fromRow((await db.query('item')).single).toRow(), i.toRow());
    await db.close();
  });
}
