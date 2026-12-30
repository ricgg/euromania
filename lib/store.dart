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

import 'backup.dart';
import 'coin_art.dart';
import 'domain.dart';
import 'europe_map.dart';
import 'items.dart';
import 'live.dart';
import 'own.dart';
import 'prices.dart';
import 'stats.dart';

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

  /// The prices of the past, one a day at most, for the chart of the collection's value.
  PriceLog priceLog = {};

  /// The collector's own Numista key. It never leaves the phone except to ask Numista.
  String numistaKey = '';
  // By default a single failed read deletes what it could not read: a passing fault of the phone would lose the key.
  static const _secrets = FlutterSecureStorage(aOptions: AndroidOptions(resetOnError: false));

  /// Null when it is not there. Tried again before giving up; [failed] is told when it may be there but cannot be read.
  Future<String?> _secret(String key, {void Function()? failed}) async {
    for (final wait in const [0, 150, 600]) {
      await Future<void>.delayed(Duration(milliseconds: wait));
      try { return await _secrets.read(key: key); } on PlatformException { /* Again. */ }
    }
    failed?.call();
    return null;
  }

  /// The key is kept, but this time the phone would not give it.
  bool keyUnreadable = false;
  late final numista = Numista(http.Client(), onRequest: _countRequest,
    readIssuer: (cc) => _prefs.getString('issuer$cc'), writeIssuer: (cc, code) => unawaited(_prefs.setString('issuer$cc', code)));

  CountBy get countBy => CountBy.values.asNameMap()[_prefs.getString('countBy')] ?? CountBy.yearAndMint;
  String get name => _prefs.getString('name') ?? '';
  /// The map of the analytics.
  late final Europe europe;

  /// The kind of coins the app shows, for those who collect only one. The others are out of the album, but any I hold are kept and still count in the analytics.
  Scope get visible => Scope.values.asNameMap()[_prefs.getString('visible')] ?? Scope.all;
  Future<void> setVisible(Scope v) async { await _prefs.setString('visible', v.name); _fill(); notifyListeners(); }

  /// Whether they have said what they collect. The app asks once.
  bool get chosen => _prefs.containsKey('visible');

  void _fill() { final all = slotsOf(coins, countBy); _slotOf = {for (final s in all) for (final p in s.pieces) p.key: s}; slots = [for (final s in all) if (s.inScope(visible)) s]; }
  Map<String, Slot>? _slotOf;

  /// The gap a piece fills, also when its kind is not shown.
  Slot? slotOf(String piece) => (_slotOf ??= {for (final s in slotsOf(coins, countBy)) for (final p in s.pieces) p.key: s})[piece];

  /// The series of eight coins, by country and year.
  late final yearSets = yearSetsOf(coins);

  /// Several at once, as when a whole series is added. Gives them back, to undo it.
  Future<List<Item>> addAll(Iterable<String> pieces) async => [for (final p in pieces) await addItem(p)];

  late final Directory _pictures;

  /// From a file somebody handed over, for the versions that come without them.
  Future<int> loadPictures(Uint8List zip) async { final n = await addPictures(_pictures, zip); if (n > 0) notifyListeners(); return n; }

  File photo(String file) => File('${_photos.path}/$file');

  Future<void> open() async {
    _prefs = await SharedPreferences.getInstance();
    language.value = switch (_prefs.getString('language')) { final v? when v == 'es' || v == 'en' => v, _ => null };
    _photos = await Directory('${(await getApplicationDocumentsDirectory()).path}/photos').create(recursive: true);
    _db = await openDatabase('euromania.db', version: dbVersion, onCreate: (db, v) => migrate(db, 0, v), onUpgrade: migrate);
    coins = await compute(parseCatalogue, await rootBundle.loadString('assets/catalogue.json', cache: false));
    europe = Europe.parse(await rootBundle.loadString('assets/europe.json', cache: false));
    pictures = {for (final a in (await AssetManifest.loadFromAssetBundle(rootBundle)).listAssets()) if (a.startsWith('assets/coins/') && a.endsWith('.webp')) a};
    // Out of Android's backup, which is limited to 25 MB and is for the collection.
    final support = await getApplicationSupportDirectory();
    _pictures = Directory(Platform.isAndroid ? '${support.parent.path}/no_backup/coins' : '${support.path}/coins');
    await keepPictures(_pictures, rootBundle);
    await _load();
    numistaKey = await _secret('numista', failed: () => keyUnreadable = true) ?? '';
    _fill();
    _count();
    _live = Live(http.Client(), readToken: () => _secret('live'), writeToken: (v) => _secrets.write(key: 'live', value: v));
    myId = ShareId.parse(await _secret('shareId') ?? '');
    if (updatePending && numistaKey.isNotEmpty) unawaited(updateCollection());
    unawaited(refresh().catchError((_) => <String>[], test: (e) => e is LiveException));
  }

  /// What is in the database.
  Future<void> _load() async {
    items = {for (final r in await _db.query('item', orderBy: 'added')) r['id'] as String: Item.fromRow(r)};
    for (final i in [...items.values]) { if (i.number == 0) { final n = i.copyWith(number: takeNumber(i.piece)); items[i.id] = n; await write(n); } }
    prices = {for (final r in await _db.query('price')) r['piece'] as String: Price(r['typeId'] as int, r['title'] as String,
      {for (final e in (jsonDecode(r['prices'] as String) as Map).entries) e.key as String: (e.value as num).toDouble()}, DateTime.fromMillisecondsSinceEpoch(r['at'] as int), issueId: r['issueId'] as int?)};
    priceLog = {};
    for (final r in await _db.query('price_log', orderBy: 'at')) {
      (priceLog[r['piece'] as String] ??= []).add((DateTime.fromMillisecondsSinceEpoch(r['at'] as int), {for (final e in (jsonDecode(r['prices'] as String) as Map).entries) e.key as String: (e.value as num).toDouble()}));
    }
    ownCollections = [for (final r in await _db.query('own_collection', orderBy: 'added')) OwnCollection.fromRow(r)];
    ownCoins = {for (final r in await _db.query('own_coin', orderBy: 'added')) r['id'] as String: OwnCoin.fromRow(r)};
    await _loadFriends();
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

  Future<void> setCountBy(CountBy v) async { await _prefs.setString('countBy', v.name); _fill(); notifyListeners(); }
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
    final i = Item(newId(), piece, DateTime.now().millisecondsSinceEpoch, number: takeNumber(piece));
    await save(i);
    return i;
  }

  /// The next number for a coin like that. The last one given is remembered, so that of a coin that left does not come back on another.
  @protected
  int takeNumber(String piece) {
    final key = 'number ${pieceOf(piece)?.code ?? piece}', n = (_prefs.getInt(key) ?? 0) + 1;
    unawaited(_prefs.setInt(key, n));
    return n;
  }

  /// "2023 DE J #2".
  String nameOf(Item i) => '${pieceOf(i.piece)?.code ?? i.piece} #${i.number}';

  /// Says it is another year or mint than was thought. With another name, it takes a number of that name.
  Future<void> changePiece(String id, String piece) async {
    final i = items[id];
    if (i == null || i.piece == piece) return;
    final same = pieceOf(i.piece)?.code == pieceOf(piece)?.code;
    await save(i.copyWith(piece: piece, number: same ? i.number : takeNumber(piece)));
  }

  /// Whether each coin has its own details, or only how many there are is kept. Those written before are not lost either way.
  bool get profiles => _prefs.getBool('profiles') ?? true;
  Future<void> setProfiles(bool v) async { await _prefs.setBool('profiles', v); notifyListeners(); }

  /// The coin as it is valued. When only quantities are kept nobody is asked for a condition, so it is taken as circulated, the least it can be.
  Item valued(Item i) => profiles || i.grade.isNotEmpty ? i : i.copyWith(grade: 'C');

  /// Which one goes when there is one fewer: the newest without details, or else the newest.
  Item? lastOf(String piece) { final l = itemsOf(piece); return l.where((i) => i.blank).lastOrNull ?? l.lastOrNull; }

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

  /// Whether new photos are cut to the coin, on the same ground and with the same light.
  bool get cropPhotos => _prefs.getBool('cropPhotos') ?? true;
  Future<void> setCropPhotos(bool v) async { await _prefs.setBool('cropPhotos', v); notifyListeners(); }

  // The user's own collections, apart from the euro one: none of it is shared.

  List<OwnCollection> ownCollections = [];
  Map<String, OwnCoin> ownCoins = {};
  List<OwnCoin> coinsOf(String collection) => [for (final c in ownCoins.values) if (c.collection == collection) c];

  @protected
  Future<void> put(String table, Map<String, Object?> row) => _db.insert(table, row, conflictAlgorithm: ConflictAlgorithm.replace);
  @protected
  Future<void> drop(String table, String id) => _db.delete(table, where: 'id = ?', whereArgs: [id]);

  /// Copies a photo inside the app and gives back its name.
  @protected
  Future<String> keepPhoto(String path) async { final f = '${newId()}.jpg'; await File(path).copy(photo(f).path); return f; }
  @protected
  Future<void> deletePhoto(String file) => _deletePhoto(file);

  Future<OwnCollection> createCollection(String name) async { final c = OwnCollection(newId(), name, DateTime.now().millisecondsSinceEpoch); await saveCollection(c); return c; }

  Future<void> saveCollection(OwnCollection c) async {
    await put('own_collection', c.toRow());
    final at = ownCollections.indexWhere((x) => x.id == c.id);
    ownCollections = [...ownCollections];
    if (at < 0) { ownCollections.add(c); } else { ownCollections[at] = c; }
    notifyListeners();
  }

  Future<void> deleteCollection(String id) async {
    for (final c in coinsOf(id)) { await deleteCoin(c.id); }
    await drop('own_collection', id);
    ownCollections = [for (final c in ownCollections) if (c.id != id) c];
    notifyListeners();
  }

  /// With its photos in order: those already kept, by name, and the new ones, by path. A photo left out is deleted once the coin is safe.
  Future<void> saveCoin(OwnCoin coin, List<({bool kept, String at})> photos) async {
    final files = [for (final p in photos) p.kept ? p.at : await keepPhoto(p.at)];
    final old = ownCoins[coin.id], key = ownKey(coin.id);
    // Another coin of Numista, or another year of it: what was asked is not its price.
    if (old != null && (old.numista != coin.numista || old.yearNumber != coin.yearNumber)) { prices.remove(key); priceLog.remove(key); _asked.remove(key); await erasePrice(key); }
    final c = _priced(coin.withPhotos(files));
    await put('own_coin', c.toRow());
    ownCoins[c.id] = c;
    notifyListeners();
    for (final p in old?.photos ?? const <String>[]) { if (!files.contains(p)) await deletePhoto(p); }
  }

  Future<void> deleteCoin(String id) async {
    final c = ownCoins.remove(id);
    if (c == null) return;
    notifyListeners();
    await drop('own_coin', id);
    prices.remove(ownKey(id)); priceLog.remove(ownKey(id));
    await erasePrice(ownKey(id));
    for (final p in c.photos) { await deletePhoto(p); }
  }

  /// Under what its price is kept, beside those of the euros.
  static String ownKey(String id) => 'own $id';

  /// With Numista's value for its condition, when there is one.
  OwnCoin _priced(OwnCoin c) => switch (c.numista == null ? null : prices[ownKey(c.id)]?.worth(c.grade)) { final v? => c.withValue(v), _ => c };

  @protected
  Future<Price> askOwn(OwnCoin c) {
    final issue = prices[ownKey(c.id)]?.issueId;
    return issue != null ? numista.priceOf(numistaKey, Candidate(c.numista!, ''), issue) : numista.priceIn(numistaKey, c.numista!, c.yearNumber ?? 0);
  }

  /// Asks Numista for the price of a coin of mine and keeps it as its value.
  Future<void> loadOwn(String id) async {
    final asked = ownCoins[id];
    if (asked?.numista == null) return;
    final price = await askOwn(asked!), now = ownCoins[id];
    // It may have been changed or deleted meanwhile.
    if (now == null || now.numista != asked.numista || now.yearNumber != asked.yearNumber) return;
    await _keepPrice(ownKey(id), price);
    final c = ownCoins[id] = _priced(now);
    notifyListeners();
    await put('own_coin', c.toRow());
  }

  /// Whether to ask now, on opening the coin, as with the euros.
  bool wantsOwn(OwnCoin c) => c.numista != null && _wants(ownKey(c.id));
  bool isOwnStale(OwnCoin c) => _stale(ownKey(c.id));

  /// Everything the collector has put in, in one file; or only one of their own collections.
  Future<File> exportBackup(String name, {String? collection}) async {
    final f = File('${(await getTemporaryDirectory()).path}/$name');
    await writeBackup(_db, _photos, _prefs, f, collection: collection);
    return f;
  }

  Future<Restored> importBackup(Stream<List<int>> bytes) async {
    final f = File('${(await getTemporaryDirectory()).path}/${newId()}.zip');
    try {
      await bytes.cast<List<int>>().pipe(f.openWrite());
      final r = await readBackup(_db, _photos, _prefs, f, (p) => pieceOf(p)?.code);
      language.value = switch (_prefs.getString('language')) { final v? when v == 'es' || v == 'en' => v, _ => null };
      await _load(); _fill(); _changed(); _count();
      return r;
    } finally { if (await f.exists()) await f.delete(); }
  }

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

  /// What is wrong with a key, or null when it works.
  Future<Trouble?> tryKey(String key) async { try { await numista.check(key); return null; } on PriceException catch (e) { return e.trouble; } }

  Future<void> setNumistaKey(String v) async {
    numistaKey = v.trim();
    keyUnreadable = false;
    if (numistaKey.isEmpty) { await _secrets.delete(key: 'numista'); } else {
      try { await _secrets.write(key: 'numista', value: numistaKey); }
      // What is there and cannot be read may be in the way.
      on PlatformException { await _secrets.delete(key: 'numista'); await _secrets.write(key: 'numista', value: numistaKey); }
    }
    notifyListeners();
  }

  /// Requests made to Numista from this phone in the calendar month, which is how it counts them.
  int get requests => _prefs.getString('requestsMonth') == _month() ? _prefs.getInt('requests') ?? 0 : 0;
  static String _month() { final d = DateTime.now(); return '${d.year}-${d.month}'; }

  void _countRequest() {
    final n = requests + 1;
    unawaited(_prefs.setInt('requests', n));
    unawaited(_prefs.setString('requestsMonth', _month()));
    final today = requestsToday + 1;
    unawaited(_prefs.setInt('requestsToday', today));
    unawaited(_prefs.setString('requestsDay', _day()));
    notifyListeners();
  }

  /// What the collector drew on the full-screen chart, as the chart saves it.
  String get drawings => _prefs.getString('chartDrawings') ?? '[]';
  Future<void> setDrawings(String v) => _prefs.setString('chartDrawings', v);

  /// After how many days a price is stale. Up to the collector.
  int get refreshDays => _prefs.getInt('refreshDays') ?? 15;
  static const maxRefreshDays = 365;
  Future<void> setRefreshDays(int v) async { await _prefs.setInt('refreshDays', v.clamp(1, maxRefreshDays)); _asked.clear(); notifyListeners(); }

  /// Whether a price is missing or has reached those days.
  bool isStale(Piece p) => _stale(p.key);
  bool _stale(String key) => (prices[key]?.age ?? refreshDays) >= refreshDays;

  /// Whether opening a coin asks for its price. Off at first: each coin uses up some of the monthly allowance.
  Future<void> setLanguage(String? v) async {
    if (v == null) { await _prefs.remove('language'); } else { await _prefs.setString('language', v); }
    language.value = v;
  }

  bool get autoPrice => _prefs.getBool('autoPrice') ?? false;
  Future<void> setAutoPrice(bool v) async { await _prefs.setBool('autoPrice', v); _asked.clear(); notifyListeners(); }

  final _asked = <String>{};

  /// Whether to ask now, on opening the coin: only what is missing or stale, and once each time the app runs.
  bool wantsPrice(Piece p) => _wants(p.key);
  bool _wants(String key) => autoPrice && numistaKey.isNotEmpty && _stale(key) && _asked.add(key);

  /// Coins whose match the collector turned down: from then on they are asked, never guessed.
  final _doubted = <String>{};

  /// Numista's coin for others of the same one: another mint, or another year of an ordinary design.
  List<Candidate> _relatives(Piece p) {
    final found = <int, Candidate>{};
    for (final o in piecesOf(coins.where((c) => c.id == p.coin.id || !p.coin.commemorative && !c.commemorative && c.cc == p.coin.cc && c.series == p.coin.series && c.face == p.coin.face))) {
      final x = prices[o.key];
      if (x != null) found[x.typeId] = Candidate(x.typeId, x.title);
    }
    return found.values.toList();
  }

  /// Asks Numista and keeps the answer. [choose] settles which coin it is when the titles do not; null leaves it unasked.
  /// It takes one request when the coin is known, and up to three or four the first time.
  Future<void> loadPrice(Piece p, Future<Candidate?> Function(List<Candidate>) choose) async {
    final known = prices[p.key], doubted = _doubted.contains(p.coin.id);
    if (known?.issueId != null) return _keepPrice(p.key, await numista.priceOf(numistaKey, Candidate(known!.typeId, known.title), known.issueId!));
    if (!doubted) {
      for (final type in _relatives(p)) {
        // An ordinary design may be split in two there, by the map: then that year is in the other.
        try { return await _keepPrice(p.key, await numista.price(numistaKey, p, type)); } on PriceException catch (e) { if (e.trouble != Trouble.notFound) rethrow; }
      }
    }
    final list = await numista.candidates(numistaKey, p.coin);
    final alone = coins.where((c) => c.cc == p.coin.cc && c.year == p.coin.year && c.commemorative == p.coin.commemorative && c.face == p.coin.face).length == 1;
    final type = !doubted && isClear(p.coin, list, alone: alone) ? list.first : await choose(list);
    if (type == null) return;
    await _keepPrice(p.key, await numista.price(numistaKey, p, type));
    _doubted.remove(p.coin.id);
  }

  Future<void> _keepPrice(String key, Price price) async {
    prices[key] = price;
    final log = priceLog[key] ??= [];
    if (log.isNotEmpty && dayOf(log.last.$1) == dayOf(price.at)) log.removeLast();
    log.add((price.at, price.byGrade));
    notifyListeners();
    await writePrice(key, price);
  }

  @protected
  Future<void> writePrice(String key, Price price) async {
    await _db.insert('price_log', {'piece': key, 'day': '${dayOf(price.at)}', 'at': price.at.millisecondsSinceEpoch, 'prices': jsonEncode(price.byGrade)}, conflictAlgorithm: ConflictAlgorithm.replace);
    await _db.insert('price', {'piece': key, 'typeId': price.typeId, 'issueId': price.issueId, 'title': price.title, 'prices': jsonEncode(price.byGrade), 'at': price.at.millisecondsSinceEpoch}, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @protected
  Future<void> erasePrice(String key) async { for (final table in ['price', 'price_log']) { await _db.delete(table, where: 'piece = ?', whereArgs: [key]); } }

  /// Forgets a price, and with it which Numista coin it came from.
  Future<void> forgetPrice(Coin c) async {
    _doubted.add(c.id);
    for (final p in piecesOf([c])) {
      prices.remove(p.key); priceLog.remove(p.key);
      await erasePrice(p.key);
    }
    notifyListeners();
  }

  // Bringing the whole collection up to date, a part each day so that the month's allowance lasts.

  static const perDay = 100;

  /// Requests kept back each month for the coins opened by hand.
  static const reserve = 200;

  bool updating = false;
  int updated = 0, toUpdate = 0;

  /// Those Numista did not place by itself. They wait for the collector to open them.
  final unplaced = <String>{};

  /// My coins without a price or with a stale one.
  List<Piece> get due => [for (final p in piecesOf(coins)) if (owned.containsKey(p.key) && !unplaced.contains(p.key) && isStale(p)) p];

  /// Roughly what it takes, so the collector can decide.
  int cost(List<Piece> l) => l.fold(0, (n, p) => n + (prices[p.key]?.issueId != null ? 1 : 3));

  /// Whether some are left for the next days.
  bool get updatePending => _prefs.getBool('updatePending') ?? false;
  Future<void> setUpdatePending(bool v) => _prefs.setBool('updatePending', v);

  int get requestsToday => _prefs.getString('requestsDay') == _day() ? _prefs.getInt('requestsToday') ?? 0 : 0;
  static String _day() { final d = DateTime.now(); return '${d.year}-${d.month}-${d.day}'; }

  /// Stops at the day's part or when told; what is left goes on by itself on opening the app another day.
  Future<PriceException?> updateCollection() async {
    if (updating) return null;
    final list = due;
    updating = true; updated = 0; toUpdate = list.length;
    await setUpdatePending(true);
    notifyListeners();
    PriceException? problem;
    try {
      for (final p in list) {
        if (!updating || requestsToday >= perDay || requests >= Numista.allowance - reserve) break;
        try {
          await loadPrice(p, (_) async => null);
          if (isStale(p)) unplaced.add(p.key);
        } on PriceException catch (e) {
          if (e.trouble != Trouble.notFound && e.trouble != Trouble.unexpected) { problem = e; break; }
          unplaced.add(p.key);
        }
        updated++;
        notifyListeners();
      }
    } finally {
      updating = false;
      if (due.isEmpty) await setUpdatePending(false);
      notifyListeners();
    }
    return problem;
  }

  Future<void> stopUpdate() async { updating = false; await setUpdatePending(false); notifyListeners(); }

  late final _pieces = {for (final p in piecesOf(coins)) p.key: p};
  Piece? pieceOf(String key) => _pieces[key];

  /// The potential value of the collection, and how many coins count only at face value for want of a price or a condition.
  ({double total, int without}) get worth {
    var total = 0.0, without = 0;
    for (final i in items.values.map(valued)) {
      if (prices[i.piece]?.worth(i.grade) == null) without++;
      total += potentialOf(prices[i.piece]?.byGrade, i.grade, faceOf(i.piece));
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
