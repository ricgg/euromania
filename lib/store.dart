import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'coin_art.dart';
import 'domain.dart';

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

  CountBy get countBy => CountBy.values.asNameMap()[_prefs.getString('countBy')] ?? CountBy.yearAndMint;
  String get name => _prefs.getString('name') ?? '';
  File photo(String file) => File('${_photos.path}/$file');

  Future<void> open() async {
    _prefs = await SharedPreferences.getInstance();
    _photos = await Directory('${(await getApplicationDocumentsDirectory()).path}/photos').create(recursive: true);
    _db = await openDatabase('euromania.db', version: 1, onCreate: (db, _) async {
      await db.execute("CREATE TABLE owned(piece TEXT PRIMARY KEY, quantity INTEGER NOT NULL, grade TEXT NOT NULL DEFAULT '', photo TEXT)");
      await db.execute('CREATE TABLE friend(id TEXT PRIMARY KEY, name TEXT NOT NULL, sentAt INTEGER NOT NULL, pieces TEXT NOT NULL)');
    });
    coins = await compute(parseCatalogue, await rootBundle.loadString('assets/catalogue.json', cache: false));
    pictures = {for (final a in (await AssetManifest.loadFromAssetBundle(rootBundle)).listAssets()) if (a.startsWith('assets/coins/') && a.endsWith('.webp')) a};
    rows = {for (final r in await _db.query('owned')) r['piece'] as String: Owned(r['quantity'] as int, grade: r['grade'] as String, photo: r['photo'] as String?)};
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

  Future<void> deleteFriend(String id) async { await _db.delete('friend', where: 'id = ?', whereArgs: [id]); await _loadFriends(); notifyListeners(); }
}
