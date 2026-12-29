import 'dart:async';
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
import 'items.dart';
import 'live.dart';
import 'prices.dart';

class Friend {
  Friend(this.id, this.name, this.sentAt, this.pieces, {this.grades = const {}, this.code});
  final String id, name;
  final int sentAt;
  final Map<String, int> pieces;
  final Map<String, List<String>> grades;

  /// Their share ID, or null when it came as a file.
  final String? code;
}

String newId() { final r = Random.secure(); return List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join(); }

/// Everything the app knows: the catalogue, my coins and my friends' collections.
class Store extends ChangeNotifier {
  late final Database _db;
  late final SharedPreferences _prefs;
  late final Directory _photos;
  late final List<Coin> coins;
  List<Slot> slots = const [];
  Map<String, Item> items = {};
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
    _db = await openDatabase('euromania.db', version: dbVersion, onCreate: (db, v) => migrate(db, 0, v), onUpgrade: migrate);
    coins = await compute(parseCatalogue, await rootBundle.loadString('assets/catalogue.json', cache: false));
    pictures = {for (final a in (await AssetManifest.loadFromAssetBundle(rootBundle)).listAssets()) if (a.startsWith('assets/coins/') && a.endsWith('.webp')) a};
    items = {for (final r in await _db.query('item', orderBy: 'added')) r['id'] as String: Item.fromRow(r)};
    prices = {for (final r in await _db.query('price')) r['piece'] as String: Price(r['typeId'] as int, r['title'] as String,
      {for (final e in (jsonDecode(r['prices'] as String) as Map).entries) e.key as String: (e.value as num).toDouble()}, DateTime.fromMillisecondsSinceEpoch(r['at'] as int))};
    try { numistaKey = await _secrets.read(key: 'numista') ?? ''; } on PlatformException { numistaKey = ''; }
    await _loadFriends();
    slots = slotsOf(coins, countBy);
    _count();
    _live = Live(http.Client(), readToken: () => _secrets.read(key: 'live'), writeToken: (v) => _secrets.write(key: 'live', value: v));
    try { myId = ShareId.parse(await _secrets.read(key: 'shareId') ?? ''); } on PlatformException { myId = null; }
    unawaited(refresh().catchError((_) => <String>[], test: (e) => e is LiveException));
  }

  void _count() {
    owned = {};
    for (final i in items.values) { owned.update(i.piece, (n) => n + 1, ifAbsent: () => 1); }
    notifyListeners();
  }

  List<Item> itemsOf(String piece) => [for (final i in items.values) if (i.piece == piece) i];

  Future<void> _loadFriends() async => friends = [
    for (final r in await _db.query('friend', orderBy: 'name COLLATE NOCASE'))
      Friend(r['id'] as String, r['name'] as String, r['sentAt'] as int, Map<String, int>.from(jsonDecode(r['pieces'] as String)), code: r['code'] as String?,
        grades: {for (final e in (jsonDecode(r['grades'] as String) as Map).entries) e.key as String: List<String>.from(e.value)}),
  ];

  Future<void> setCountBy(CountBy v) async { await _prefs.setString('countBy', v.name); slots = slotsOf(coins, v); notifyListeners(); }
  Future<void> setName(String v) async { await _prefs.setString('name', v.trim()); _changed(); notifyListeners(); }

  /// Every change of an item passes through here.
  Future<void> save(Item i) async {
    items[i.id] = i;
    _changed();
    _count();
    await write(i);
  }

  @protected
  Future<void> write(Item i) => _db.insert('item', i.toRow(), conflictAlgorithm: ConflictAlgorithm.replace);

  Future<Item> addItem(String piece) async {
    final i = Item(newId(), piece, DateTime.now().millisecondsSinceEpoch);
    await save(i);
    return i;
  }

  Future<void> deleteItem(String id) async {
    final i = items.remove(id);
    if (i == null) return;
    _changed();
    _count();
    await erase(i);
  }

  @protected
  Future<void> erase(Item i) async {
    await _db.delete('item', where: 'id = ?', whereArgs: [i.id]);
    for (final p in i.photos) { await _deletePhoto(p); }
  }

  /// Keeps copies inside the app, so they survive the originals being deleted.
  Future<void> addPhotos(String id, List<String> paths) async {
    final files = <String>[];
    for (final path in paths) { final f = '${newId()}.jpg'; await File(path).copy(photo(f).path); files.add(f); }
    final i = items[id];
    if (i != null) await save(i.copyWith(photos: [...i.photos, ...files]));
  }

  Future<void> removePhoto(String id, String file) async {
    final i = items[id];
    if (i != null) await save(i.copyWith(photos: [for (final p in i.photos) if (p != file) p]));
    await _deletePhoto(file);
  }

  Future<void> _deletePhoto(String file) async { final f = photo(file); if (await f.exists()) await f.delete(); }

  Future<File> exportFile() async {
    final c = _mine(await _ownerId());
    return File('${(await getTemporaryDirectory()).path}/euromania.json').writeAsString(c.encode());
  }

  /// The friend's name, or null when the file is not a collection.
  Future<String?> importBytes(List<int> bytes) async {
    if (bytes.length > SharedCollection.maxBytes) return null;
    final c = SharedCollection.decode(utf8.decode(bytes, allowMalformed: true));
    if (c == null) return null;
    await _saveFriend(c.ownerId, c);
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
      type = isClear(p.coin, list, alone: coins.where((c) => c.cc == p.coin.cc && c.year == p.coin.year && c.commemorative == p.coin.commemorative).length == 1) ? list.first : await choose(list);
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
    for (final i in items.values) {
      final each = prices[i.piece]?.worth(i.grade);
      if (each == null) { without++; } else { total += each; }
    }
    return (total: total, without: without);
  }

  Future<void> _saveFriend(String id, SharedCollection c, {String? code}) async {
    await _db.insert('friend', {'id': id, 'name': c.owner, 'sentAt': c.sentAt, 'pieces': jsonEncode(c.pieces), 'grades': jsonEncode(c.grades), 'code': code}, conflictAlgorithm: ConflictAlgorithm.replace);
    await _loadFriends();
    notifyListeners();
  }

  // Sharing live. Off until the collector turns it on; from then on every change is sent a moment later.

  Live? _live;
  Timer? _sending;
  bool _busy = false;

  /// My ID while I share, or null.
  ShareId? myId;

  /// Changes not sent yet, because there is no connection or they are about to go.
  bool get unsent => myId != null && (_prefs.getBool('unsent') ?? false);

  SharedCollection _mine(String ownerId) {
    final grades = <String, List<String>>{};
    for (final i in items.values) { if (i.grade.isNotEmpty) (grades[i.piece] ??= []).add(i.grade); }
    return SharedCollection(owner: name, ownerId: ownerId, sentAt: DateTime.now().millisecondsSinceEpoch, pieces: owned, grades: grades);
  }

  Future<String> _ownerId() async {
    var id = _prefs.getString('ownerId');
    if (id == null) await _prefs.setString('ownerId', id = newId());
    return id;
  }

  /// Throws [LiveException] when it cannot be turned on, and then nothing is left shared.
  Future<void> startSharing() async {
    final id = ShareId.random();
    try { await _live!.publish(id, _mine(await _ownerId()), first: true); }
    on LostUserException { await _secrets.delete(key: 'live'); await _live!.publish(id, _mine(await _ownerId()), first: true); }
    await _secrets.write(key: 'shareId', value: '$id');
    await _prefs.setBool('unsent', false);
    myId = id;
    notifyListeners();
  }

  /// Takes the collection down; the ID stops working for good. False when this phone may no longer delete it.
  Future<bool> stopSharing() async {
    _sending?.cancel();
    var deleted = true;
    try { await _live!.remove(myId!); } on LostUserException { deleted = false; }
    await _secrets.delete(key: 'shareId');
    myId = null;
    notifyListeners();
    return deleted;
  }

  void _changed() {
    if (myId == null) return;
    unawaited(_prefs.setBool('unsent', true));
    _sending?.cancel();
    _sending = Timer(const Duration(seconds: 3), send);
  }

  Future<void> send() async {
    if (myId == null || _busy) return;
    _busy = true;
    try {
      final sent = _mine(await _ownerId());
      await _live!.publish(myId!, sent);
      // Something may have changed while it was on its way.
      if (sent.encode() == SharedCollection(owner: name, ownerId: sent.ownerId, sentAt: sent.sentAt, pieces: owned, grades: _mine(sent.ownerId).grades).encode()) await _prefs.setBool('unsent', false);
      notifyListeners();
    } on LiveException { notifyListeners(); } finally { _busy = false; }
  }

  /// The friend's name, or null when nobody shares with that ID.
  Future<String?> follow(ShareId id) async {
    final c = await _live!.fetch(id);
    if (c == null) return null;
    // Not by the owner inside: that is only what the sender says.
    await _saveFriend(await id.name(), c, code: '$id');
    return c.owner;
  }

  /// Brings the friends followed by ID up to date. Returns the names of those who no longer share; their last copy stays.
  Future<List<String>> refresh() async {
    if (unsent) await send();
    final gone = <String>[];
    for (final f in [...friends]) {
      final id = f.code == null ? null : ShareId.parse(f.code!);
      if (id != null && await follow(id) == null) gone.add(f.name);
    }
    return gone;
  }

  Future<void> deleteFriend(String id) async { await _db.delete('friend', where: 'id = ?', whereArgs: [id]); await _loadFriends(); notifyListeners(); }
}
