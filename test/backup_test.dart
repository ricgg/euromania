import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:euromania/backup.dart';
import 'package:euromania/items.dart';
import 'package:euromania/own.dart';
import 'package:euromania/privacy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A phone: its database, its photos and its settings.
class Phone {
  Phone(this.db, this.photos, this.prefs);
  final Database db; final Directory photos; final SharedPreferences prefs;
}

String? codeOf(String piece) => piece == 'gone' ? null : piece.toUpperCase();

void main() {
  sqfliteFfiInit();
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('backup'));
  tearDown(() => dir.delete(recursive: true));

  var n = 0;
  Future<Phone> phone([Map<String, Object> settings = const {}]) async {
    SharedPreferences.setMockInitialValues(settings); SharedPreferences.resetStatic();
    final db = await databaseFactoryFfi.openDatabase('${dir.path}/${++n}.db', options: OpenDatabaseOptions(version: dbVersion, onCreate: (db, v) => migrate(db, 0, v)));
    addTearDown(db.close);
    return Phone(db, await Directory('${dir.path}/photos$n').create(), await SharedPreferences.getInstance());
  }
  Future<void> photo(Phone p, String name, String text) => File('${p.photos.path}/$name').writeAsString(text);

  Future<File> full() async {
    final a = await phone({'countBy': 'design', 'profiles': false, 'refreshDays': 30, 'number A': 7, 'ownerId': 'secret-owner', 'unsent': true, 'requests': 9});
    await a.db.insert('item', const Item('1', 'a', 5, grade: 'PP', from: 'Ana', note: 'ñ', photos: ['p1.jpg', 'lost.jpg'], number: 1).toRow());
    await a.db.insert('item', const Item('2', 'a', 6, number: 2).toRow());
    await a.db.insert('own_collection', const OwnCollection('c', 'Pesetas', 1).toRow()); await a.db.insert('own_collection', const OwnCollection('d', 'Plata', 2).toRow());
    await a.db.insert('own_coin', const OwnCoin('x', 'c', 3, '100 pesetas', value: 12.5, photos: ['p2.jpg']).toRow()); await a.db.insert('own_coin', const OwnCoin('y', 'd', 4, 'Onza', photos: ['p3.jpg']).toRow());
    await a.db.insert('friend', {'id': 'f', 'name': 'Bea', 'sentAt': 1, 'pieces': '{"a":1}', 'grades': '{"a":["C"]}', 'code': 'X'});
    await a.db.insert('price', {'piece': 'a', 'typeId': 7, 'title': 't', 'prices': '{"unc":5}', 'at': 9, 'issueId': 3}); await a.db.insert('price_log', {'piece': 'a', 'day': '1', 'at': 9, 'prices': '{"unc":5.5}'});
    for (final p in ['p1', 'p2', 'p3']) { await photo(a, '$p.jpg', 'photo $p'); }
    final f = File('${dir.path}/all.zip'); await writeBackup(a.db, a.photos, a.prefs, f);
    await writeBackup(a.db, a.photos, a.prefs, File('${dir.path}/one.zip'), collection: 'c');
    return f;
  }

  test('a new phone gets everything back, but no secrets', () async {
    final f = await full(), b = await phone();
    expect(await readBackup(b.db, b.photos, b.prefs, f, codeOf), (coins: 2, own: 2, collections: 2, photos: 3));
    final items = [for (final r in await b.db.query('item', orderBy: 'added')) Item.fromRow(r)];
    expect([for (final i in items) (i.id, i.grade, i.from, i.note, i.number)], [('1', 'PP', 'Ana', 'ñ', 1), ('2', '', '', '', 2)]);
    expect(OwnCoin.fromRow((await b.db.query('own_coin', orderBy: 'added')).first).value, 12.5);
    expect((await b.db.query('friend')).single['name'], 'Bea'); expect((await b.db.query('price')).single['issueId'], 3); expect((await b.db.query('price_log')).length, 1);
    expect(await File('${b.photos.path}/p2.jpg').readAsString(), 'photo p2');
    expect((b.prefs.getString('countBy'), b.prefs.getBool('profiles'), b.prefs.getInt('refreshDays'), b.prefs.getInt('number A')), ('design', false, 30, 7));
    expect(b.prefs.getKeys().intersection({'ownerId', 'unsent', 'requests'}), isEmpty);
    // The same file again adds nothing.
    expect(await readBackup(b.db, b.photos, b.prefs, f, codeOf), (coins: 0, own: 0, collections: 0, photos: 0));
  });

  test('a phone in use loses nothing, and no two coins share a number', () async {
    final f = await full(), b = await phone({'countBy': 'yearAndMint'});
    await b.db.insert('item', const Item('mine', 'a', 1, number: 1).toRow()); await b.db.insert('item', const Item('2', 'a', 6, note: 'changed here', number: 2).toRow());
    await b.db.insert('own_collection', const OwnCollection('c', 'Mis pesetas', 1).toRow()); await photo(b, 'p2.jpg', 'mine');
    final r = await readBackup(b.db, b.photos, b.prefs, f, codeOf); expect((r.coins, r.own, r.collections), (1, 2, 1));
    final items = {for (final r in await b.db.query('item')) r['id']: Item.fromRow(r)};
    expect((items['mine']!.number, items['2']!.note, items['1']!.number), (1, 'changed here', 8)); expect(b.prefs.getInt('number A'), 8);
    expect([for (final r in await b.db.query('own_collection', orderBy: 'added')) r['name']], ['Mis pesetas', 'Plata']);
    expect(await File('${b.photos.path}/p2.jpg').readAsString(), 'mine'); expect(b.prefs.getString('countBy'), 'yearAndMint');
  });

  test('one collection goes alone', () async {
    await full(); final b = await phone();
    expect(await readBackup(b.db, b.photos, b.prefs, File('${dir.path}/one.zip'), codeOf), (coins: 0, own: 1, collections: 1, photos: 1));
    expect(await b.db.query('friend'), isEmpty); expect(b.prefs.getString('countBy'), isNull);
  });

  test('what is not a backup, is broken or means harm changes nothing', () async {
    final b = await phone(); var k = 0;
    Future<File> zip(Object? json, {String name = 'euromania.json'}) async {
      final f = File('${dir.path}/bad${k++}.zip'), z = ZipFileEncoder()..create(f.path);
      z.addArchiveFile(ArchiveFile.string(name, json is String ? json : jsonEncode(json))); z.addArchiveFile(ArchiveFile.string('photos/../../evil.jpg', 'x')); await z.close(); return f;
    }
    Map<String, Object?> item(Map<String, Object?> change) => {'euromania': 1, 'tables': {'item': [const Item('ok', 'a', 1).toRow(), {...const Item('1', 'a', 5).toRow(), ...change}]}};
    for (final f in [await (File('${dir.path}/text.zip')..writeAsStringSync('hello')).create(), await zip('{}', name: 'other.json'), await zip('not json'), await zip({'tables': {}}), await zip({'euromania': 1}),
      await zip(item({'grade': 5})), await zip(item({'id': null})), await zip(item({'photos': '["../../evil.jpg"]'}))]) {
      await expectLater(readBackup(b.db, b.photos, b.prefs, f, codeOf), throwsA(isA<BackupException>().having((e) => e.newer, 'newer', isFalse)));
    }
    await expectLater(readBackup(b.db, b.photos, b.prefs, await zip({'euromania': 2}), codeOf), throwsA(isA<BackupException>().having((e) => e.newer, 'newer', isTrue)));
    expect(await b.db.query('item'), isEmpty); expect(b.photos.listSync(), isEmpty); expect(File('${dir.path}/evil.jpg').existsSync(), isFalse);
    // A coin this catalogue does not have is left out, not a crash.
    expect((await readBackup(b.db, b.photos, b.prefs, await zip(item({'piece': 'gone'})), codeOf)).coins, 1);
  });

  test('the privacy policy says the same inside and outside the app', () {
    final page = File('PRIVACY.md').readAsStringSync();
    for (final (a, b, c, d) in privacy) { expect(page, contains('## $a\n\n$b\n')); expect(page, contains('## $c\n\n$d\n')); }
    expect(privacyDate.allMatches(page).length, 2);
  });
}
