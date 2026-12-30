import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'domain.dart';

/// One coin the collector holds, with where it came from. Two alike are two items. All but [id] and [piece] is optional.
class Item {
  const Item(this.id, this.piece, this.added, {this.grade = '', this.how = '', this.from = '', this.place = '', this.when = '', this.note = '', this.photos = const [], this.number = 0});

  Item.fromRow(Map<String, Object?> r) : this(r['id'] as String, r['piece'] as String, r['added'] as int,
    grade: r['grade'] as String, how: r['how'] as String, from: r['giver'] as String, place: r['place'] as String,
    when: r['acquired'] as String, note: r['note'] as String, photos: List<String>.from(jsonDecode(r['photos'] as String)), number: r['number'] as int? ?? 0);

  final String id;

  /// The [Piece.key] of the coin: which year and which mint.
  final String piece;
  final int added;
  final String grade, how, from, place, note;

  /// As the collector writes it: a year, a month or a full date.
  final String when;
  final List<String> photos;

  /// Its number among my coins with the same [Piece.code]. It never changes, nor is it given again. 0 until it has one.
  final int number;

  Item copyWith({String? piece, String? grade, String? how, String? from, String? place, String? when, String? note, List<String>? photos, int? number}) => Item(id, piece ?? this.piece, added,
    grade: grade ?? this.grade, how: how ?? this.how, from: from ?? this.from, place: place ?? this.place, when: when ?? this.when, note: note ?? this.note, photos: photos ?? this.photos, number: number ?? this.number);

  Map<String, Object?> toRow() => {'id': id, 'piece': piece, 'added': added, 'grade': grade, 'how': how, 'giver': from, 'place': place, 'acquired': when, 'note': note, 'photos': jsonEncode(photos), 'number': number};

  /// Whether it holds anything the collector wrote or took.
  bool get blank => [grade, how, from, place, when, note].every((x) => x.isEmpty) && photos.isEmpty;

  /// What tells it apart in a list.
  String get summary => [if (grade.isNotEmpty) grades[grade] ?? grade, if (how.isNotEmpty) hows[how] ?? how, if (from.isNotEmpty) from, if (place.isNotEmpty) place, if (when.isNotEmpty) when].join(' · ');
}

Map<String, String> get grades => {'C': t('Circulada', 'Circulated'), 'UNC': t('Sin circular', 'Uncirculated'), 'BU': 'BU', 'PP': 'Proof'};
Map<String, String> get hows => {'gift': t('Regalo', 'Gift'), 'change': t('Del cambio', 'From change'), 'bought': t('Compra', 'Bought'), 'swap': t('Intercambio', 'Swap')};

const _owned = "CREATE TABLE owned(piece TEXT PRIMARY KEY, quantity INTEGER NOT NULL, grade TEXT NOT NULL DEFAULT '', photo TEXT)";
const _friend = 'CREATE TABLE friend(id TEXT PRIMARY KEY, name TEXT NOT NULL, sentAt INTEGER NOT NULL, pieces TEXT NOT NULL)';
const _price = 'CREATE TABLE price(piece TEXT PRIMARY KEY, typeId INTEGER NOT NULL, title TEXT NOT NULL, prices TEXT NOT NULL, at INTEGER NOT NULL)';
const _item = 'CREATE TABLE item(id TEXT PRIMARY KEY, piece TEXT NOT NULL, added INTEGER NOT NULL, grade TEXT NOT NULL, how TEXT NOT NULL, giver TEXT NOT NULL, place TEXT NOT NULL, acquired TEXT NOT NULL, note TEXT NOT NULL, photos TEXT NOT NULL)';

const dbVersion = 8;

/// 1: a quantity for each piece ("owned"). 2: prices. 3: an item for each coin. 4: friends by ID. 5: Numista's number for each year and mint. 6: the prices of the past. 7: a number for each coin. 8: the user's own collections.
Future<void> migrate(Database db, int from, int _) async {
  if (from < 1) { await db.execute(_owned); await db.execute(_friend); }
  if (from < 2) await db.execute(_price);
  if (from < 3) {
    await db.execute(_item);
    // "owned" is not used any more, but it stays as it was: it is the only copy of the collection from before.
    for (final r in await db.query('owned', where: 'quantity > 0')) {
      final piece = r['piece'] as String, photo = r['photo'] as String?;
      for (var i = 0; i < (r['quantity'] as int); i++) {
        await db.insert('item', Item('$piece#$i', piece, i, grade: r['grade'] as String, photos: [if (i == 0 && photo != null) photo]).toRow()..remove('number'));
      }
    }
  }
  if (from < 4) {
    await db.execute('ALTER TABLE friend ADD COLUMN code TEXT');
    await db.execute("ALTER TABLE friend ADD COLUMN grades TEXT NOT NULL DEFAULT '{}'");
  }
  if (from < 5) await db.execute('ALTER TABLE price ADD COLUMN issueId INTEGER');
  if (from < 6) {
    await db.execute('CREATE TABLE price_log(piece TEXT NOT NULL, day TEXT NOT NULL, at INTEGER NOT NULL, prices TEXT NOT NULL, PRIMARY KEY(piece, day))');
    await db.execute("INSERT INTO price_log SELECT piece, '', at, prices FROM price");
  }
  // The numbers are given on opening: they take the catalogue.
  if (from < 7) await db.execute('ALTER TABLE item ADD COLUMN number INTEGER NOT NULL DEFAULT 0');
  if (from < 8) {
    await db.execute('CREATE TABLE own_collection(id TEXT PRIMARY KEY, name TEXT NOT NULL, added INTEGER NOT NULL)');
    await db.execute('CREATE TABLE own_coin(id TEXT PRIMARY KEY, collection TEXT NOT NULL, added INTEGER NOT NULL, data TEXT NOT NULL)');
  }
}
