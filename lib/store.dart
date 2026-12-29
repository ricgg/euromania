import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'coin_art.dart';
import 'domain.dart';
import 'prices.dart';

class Owned {
  const Owned(this.quantity, {this.grade = '', this.photo});
  final int quantity;
  final String grade;
  final String? photo;
}

class Friend {
  Friend(this.id, this.name, this.sentAt, this.pieces);
  final String id, name;
  final int sentAt;
  final Map<String, int> pieces;
}

const _priceTable = 'CREATE TABLE price(piece TEXT PRIMARY KEY, typeId INTEGER NOT NULL, title TEXT NOT NULL, prices TEXT NOT NULL, at INTEGER NOT NULL)';

String newId() { final r = Random.secure(); return List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join(); }

/// Everything the app knows: the catalogue, my coins and my friends' collections.
class Store extends ChangeNotifier {
  late final Database _db;
  late final SharedPreferences _prefs;
  late final Directory _photos;
  late final List<Coin> coins;
  List<Slot> slots = const [];
  Map<String, Owned> rows = {};
  Map<String, int> owned = {};
  List<Friend> friends = [];
  Map<String, Price> prices = {};

  /// The collector's own Numista key. It never leaves the phone except to ask Numista.
  String numistaKey = '';
  static const _secrets = FlutterSecureStorage();
  final numista = Numista(http.Client());

  CountBy get countBy => CountBy.values.asNameMap()[_prefs.getString('countBy')] ?? CountBy.yearAndMint;
  String get name => _prefs.getString('name') ?? '';
  File photo(String file) => File('${_photos.path}/$file');

  Future<void> open() async {
    _prefs = await SharedPreferences.getInstance();
    _photos = await Directory('${(await getApplicationDocumentsDirectory()).path}/photos').create(recursive: true);
    _db = await openDatabase('euromania.db', version: 2, onUpgrade: (db, from, _) async { if (from < 2) await db.execute(_priceTable); }, onCreate: (db, _) async {
      await db.execute("CREATE TABLE owned(piece TEXT PRIMARY KEY, quantity INTEGER NOT NULL, grade TEXT NOT NULL DEFAULT '', photo TEXT)");
      await db.execute('CREATE TABLE friend(id TEXT PRIMARY KEY, name TEXT NOT NULL, sentAt INTEGER NOT NULL, pieces TEXT NOT NULL)');
      await db.execute(_priceTable);
    });
    coins = await compute(parseCatalogue, await rootBundle.loadString('assets/catalogue.json', cache: false));
    pictures = {for (final a in (await AssetManifest.loadFromAssetBundle(rootBundle)).listAssets()) if (a.startsWith('assets/coins/') && a.endsWith('.webp')) a};
    rows = {for (final r in await _db.query('owned')) r['piece'] as String: Owned(r['quantity'] as int, grade: r['grade'] as String, photo: r['photo'] as String?)};
    prices = {for (final r in await _db.query('price')) r['piece'] as String: Price(r['typeId'] as int, r['title'] as String,
      {for (final e in (jsonDecode(r['prices'] as String) as Map).entries) e.key as String: (e.value as num).toDouble()}, DateTime.fromMillisecondsSinceEpoch(r['at'] as int))};
    try { numistaKey = await _secrets.read(key: 'numista') ?? ''; } on PlatformException { numistaKey = ''; }
    await _loadFriends();
    slots = slotsOf(coins, countBy);
    _count();
  }

  void _count() { owned = {for (final r in rows.entries) if (r.value.quantity > 0) r.key: r.value.quantity}; notifyListeners(); }

  Future<void> _loadFriends() async => friends = [
    for (final r in await _db.query('friend', orderBy: 'name COLLATE NOCASE'))
      Friend(r['id'] as String, r['name'] as String, r['sentAt'] as int, Map<String, int>.from(jsonDecode(r['pieces'] as String))),
  ];

  Future<void> setCountBy(CountBy v) async { await _prefs.setString('countBy', v.name); slots = slotsOf(coins, v); notifyListeners(); }
  Future<void> setName(String v) async { await _prefs.setString('name', v.trim()); notifyListeners(); }

  Future<void> _save(String piece, Owned o) async {
    rows[piece] = o;
    _count();
    await _db.insert('owned', {'piece': piece, 'quantity': o.quantity, 'grade': o.grade, 'photo': o.photo}, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Owned row(String piece) => rows[piece] ?? const Owned(0);

  /// At zero the row stays: the grade and photo come back if the coin does.
  Future<void> add(String piece, int n) { final o = row(piece); return _save(piece, Owned((o.quantity + n).clamp(0, 999), grade: o.grade, photo: o.photo)); }
  Future<void> setGrade(String piece, String grade) { final o = row(piece); return _save(piece, Owned(o.quantity, grade: grade, photo: o.photo)); }

  /// Keeps a copy inside the app, so it survives the original being deleted. Null removes the photo.
  Future<void> setPhoto(String piece, String? path) async {
    final o = row(piece);
    String? file;
    if (path != null) { file = '${newId()}.jpg'; await File(path).copy(photo(file).path); }
    await _save(piece, Owned(o.quantity, grade: o.grade, photo: file));
    if (o.photo != null) { final old = photo(o.photo!); if (await old.exists()) await old.delete(); }
  }

  Future<File> exportFile() async {
    var id = _prefs.getString('ownerId');
    if (id == null) await _prefs.setString('ownerId', id = newId());
    final c = SharedCollection(owner: name, ownerId: id, sentAt: DateTime.now().millisecondsSinceEpoch, pieces: owned);
    return File('${(await getTemporaryDirectory()).path}/euromania.json').writeAsString(c.encode());
  }

  /// The friend's name, or null when the file is not a collection.
  Future<String?> importBytes(List<int> bytes) async {
    if (bytes.length > SharedCollection.maxBytes) return null;
    final c = SharedCollection.decode(utf8.decode(bytes, allowMalformed: true));
    if (c == null) return null;
    await _db.insert('friend', {'id': c.ownerId, 'name': c.owner, 'sentAt': c.sentAt, 'pieces': jsonEncode(c.pieces)}, conflictAlgorithm: ConflictAlgorithm.replace);
    await _loadFriends(); notifyListeners();
    return c.owner;
  }

  Future<void> setNumistaKey(String v) async {
    numistaKey = v.trim();
    await (numistaKey.isEmpty ? _secrets.delete(key: 'numista') : _secrets.write(key: 'numista', value: numistaKey));
    notifyListeners();
  }

  /// Asks Numista and keeps the answer. [choose] settles which coin it is when the titles do not.
  Future<void> loadPrice(Piece p, Future<Candidate?> Function(List<Candidate>) choose) async {
    final known = prices[p.key] ?? p.coin.mints.map((m) => prices[Piece(p.coin, m).key]).nonNulls.firstOrNull;
    var type = known == null ? null : Candidate(known.typeId, known.title);
    if (type == null) {
      final list = await numista.candidates(numistaKey, p.coin);
      type = isClear(p.coin, list) ? list.first : await choose(list);
      if (type == null) return;
    }
    final price = await numista.price(numistaKey, p, type);
    prices[p.key] = price;
    notifyListeners();
    await _db.insert('price', {'piece': p.key, 'typeId': price.typeId, 'title': price.title, 'prices': jsonEncode(price.byGrade), 'at': price.at.millisecondsSinceEpoch}, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Forgets a price, and with it which Numista coin it came from.
  Future<void> forgetPrice(Coin c) async {
    for (final p in piecesOf([c])) { prices.remove(p.key); await _db.delete('price', where: 'piece = ?', whereArgs: [p.key]); }
    notifyListeners();
  }

  /// What the priced coins of the collection add up to, and how many have no figure.
  ({double total, int without}) get worth {
    var total = 0.0, without = 0;
    for (final e in owned.entries) {
      final each = prices[e.key]?.worth(row(e.key).grade);
      if (each == null) { without += e.value; } else { total += each * e.value; }
    }
    return (total: total, without: without);
  }

  Future<void> deleteFriend(String id) async { await _db.delete('friend', where: 'id = ?', whereArgs: [id]); await _loadFriends(); notifyListeners(); }
}
