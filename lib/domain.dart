import 'dart:convert';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart' show ValueNotifier;

import 'package:intl/intl.dart';

/// Set only by tests.
String? languageForTests;

/// The language picked in the settings, 'es' or 'en'. When null, the phone's decides.
final language = ValueNotifier<String?>(null);

bool get isEnglish => (languageForTests ?? language.value ?? PlatformDispatcher.instance.locale.languageCode) != 'es';

/// Every text on screen goes through here, in both languages.
String t(String es, String en) => isEnglish ? en : es;

String euros(double v) => NumberFormat.currency(locale: isEnglish ? 'en' : 'es', symbol: '€').format(v);
String number(int n) => NumberFormat.decimalPattern(isEnglish ? 'en' : 'es').format(n);

/// One issue: a country, a year and a design.
/// [kind] is "comm", "joint" (issued by every euro country) or "reg" (ordinary).
class Coin {
  const Coin({
    required this.id, required this.cc, required this.year, required this.kind, this.es, this.en, this.descEs, this.descEn,
    this.face = 200, this.mintage, this.dateEs, this.dateEn, this.mints = const [], this.byMint = const {}, this.setsOnly = false, this.series, this.motif = 'star',
  });

  factory Coin.fromJson(Map<String, dynamic> j) => Coin(
    id: j['id'], cc: j['cc'], year: j['year'], kind: j['kind'], es: j['es'], en: j['en'], descEs: j['descEs'], descEn: j['descEn'],
    face: j['face'] ?? 200, mintage: j['mintage'], dateEs: j['dateEs'], dateEn: j['dateEn'], mints: List<String>.from(j['mints'] ?? const []),
    byMint: Map<String, int>.from(j['byMint'] ?? const {}), setsOnly: j['setsOnly'] ?? false, series: j['series'], motif: j['motif'] ?? 'star',
  );

  final String id, cc, kind, motif;
  final int year;

  /// What it is worth in cents: 200 for the 2 euro coins, which all the commemoratives are.
  final int face;
  final String? es, en, descEs, descEn, dateEs, dateEn;
  final int? mintage;
  final List<String> mints;
  final Map<String, int> byMint;
  final bool setsOnly;

  /// Ordinary coins only: the first year of the design it carries.
  final int? series;

  /// The name of its picture: ordinary coins share one for each design.
  String get picture => kind == 'reg' ? 'r-${cc.toLowerCase()}-$series${face == 200 ? '' : '-${face}c'}' : id;
  bool get commemorative => kind != 'reg';
  String get title => (isEnglish ? en : es ?? en) ?? (face == 200 ? t('2 euros, corriente', '2 euros, ordinary') : faceName(face));
  String? get description => isEnglish ? descEn : descEs ?? descEn;
  String? get issued => isEnglish ? dateEn : dateEs ?? dateEn;
}

/// The coins of a series, from the largest.
const seriesFaces = [200, 100, 50, 20, 10, 5, 2, 1];
String faceName(int cents) => switch (cents) { 200 => t('2 euros', '2 euros'), 100 => t('1 euro', '1 euro'), 1 => t('1 céntimo', '1 cent'), _ => t('$cents céntimos', '$cents cents') };
String faceShort(int cents) => cents >= 100 ? '${cents ~/ 100} €' : '$cents c';

final _faceInKey = RegExp(r'-(\d+)c(?:@|$)');

/// What the coin with that key is worth in euros. The key is enough, so it also goes for one the catalogue no longer has.
double faceOf(String piece) { final m = _faceInKey.firstMatch(piece); return !piece.startsWith('r-') || m == null ? 2 : int.parse(m[1]!) / 100; }

List<Coin> parseCatalogue(String text) => [for (final c in jsonDecode(text)['coins']) Coin.fromJson(c)];

/// What a collector can physically hold: a coin from one mint.
/// [mint] is empty where the catalogue has a single one.
class Piece {
  const Piece(this.coin, this.mint);
  final Coin coin;
  final String mint;
  String get key => mint.isEmpty ? coin.id : '${coin.id}@$mint';
  int? get mintage => mint.isEmpty ? coin.mintage : coin.byMint[mint];

  /// How its coins are named, before their number: "2023 DE J", or "2023 DE J 50c" when it is not of 2 euros. Two designs of one year, country and mint share it, and so their numbers.
  String get code => [coin.year, coin.cc, if (mint.isNotEmpty) mint, if (coin.face != 200) '${coin.face}c'].join(' ');
}

enum CountBy { design, yearAndMint }

enum Scope { all, commemorative, ordinary }

enum Show { all, owned, missing, repeated }

enum Order { year, rarity }

/// One gap in the album. By design it accepts any of several pieces; by year and mint, exactly one.
class Slot {
  Slot(this.key, this.pieces);
  final String key;
  final List<Piece> pieces;

  Coin get coin => pieces.first.coin;
  late final List<int> years = ({for (final p in pieces) p.coin.year}.toList()..sort());
  String get yearLabel => years.length == 1 ? '${years.first}' : '${years.first}–${years.last}';
  late final String _text = fold('${_countries[coin.cc]?.$1 ?? ''} ${countryNameEn(coin.cc)} ${coin.es ?? ''} ${coin.en ?? ''} ${coin.commemorative ? '' : _ordinaryWords(coin.face)} ${years.join(' ')}');

  int count(Map<String, int> owned) => pieces.fold(0, (n, p) => n + (owned[p.key] ?? 0));

  /// Null for a design made in several years: each year has its own.
  /// For one mint of a German commemorative only the total of the five is known, so it is that.
  int? get mintage {
    if (years.length > 1) return null;
    final own = pieces.length == 1 ? pieces.first.mintage : coin.mintage;
    return own ?? (coin.commemorative ? coin.mintage : null);
  }

  bool inScope(Scope s) => s == Scope.all || (s == Scope.commemorative) == coin.commemorative;

  bool shown(Show show, Map<String, int> owned) => switch (show) {
    Show.all => true,
    Show.owned => count(owned) > 0,
    Show.missing => count(owned) == 0,
    // Two different years of one design are not duplicates: only the same piece twice is.
    Show.repeated => pieces.any((p) => (owned[p.key] ?? 0) > 1),
  };

  /// Every word must appear somewhere: country, year or subject, in either language and without accents.
  /// A number of one or two digits is a value, so it has to be a whole word: "20" is not in 2005.
  bool matches(String query) => fold(query).split(' ').every((w) => _value.hasMatch(w) ? _words.contains(w) : _text.contains(w));
  static final _value = RegExp(r'^\d{1,2}$');
  late final _words = _text.split(' ').toSet();
}

String _ordinaryWords(int c) => 'corriente serie ordinary series ${c >= 100 ? '${c ~/ 100} euro euros' : '$c centimo centimos cent cents'}';

/// The eight coins of one country, year and mint, or as many as were issued.
class YearSet {
  YearSet(this.cc, this.year, this.mint, this.pieces);
  final String cc, mint;
  final int year;
  final List<Piece> pieces;
  int have(Map<String, int> owned) => pieces.where((p) => (owned[p.key] ?? 0) > 0).length;
  bool complete(Map<String, int> owned) => pieces.isNotEmpty && have(owned) == pieces.length;
}

/// The newest year first and, in it, by country in the order given by the catalogue and by mint.
List<YearSet> yearSetsOf(Iterable<Coin> coins) {
  final sets = <(String, int, String), List<Piece>>{};
  for (final p in piecesOf(coins)) { if (!p.coin.commemorative && !p.coin.id.contains('john-paul')) (sets[(p.coin.cc, p.coin.year, p.mint)] ??= []).add(p); }
  return [for (final e in sets.entries) YearSet(e.key.$1, e.key.$2, e.key.$3, e.value..sort((a, b) => b.coin.face - a.coin.face))]
    ..sort((a, b) => a.year != b.year ? b.year - a.year : a.cc != b.cc ? a.cc.compareTo(b.cc) : a.mint.compareTo(b.mint));
}

const _accents = {
  'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a', 'ā': 'a', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'ē': 'e', 'ė': 'e',
  'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', 'ī': 'i', 'ó': 'o', 'ò': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o', 'ú': 'u', 'ù': 'u', 'û': 'u',
  'ü': 'u', 'ū': 'u', 'ñ': 'n', 'ç': 'c', 'č': 'c', 'ć': 'c', 'š': 's', 'ž': 'z', 'ľ': 'l', 'ý': 'y', 'ř': 'r', 'ď': 'd', 'ť': 't',
};
String fold(String s) => s.toLowerCase().split('').map((c) => _accents[c] ?? c).join();

List<Piece> piecesOf(Iterable<Coin> coins) =>
    [for (final c in coins) if (c.mints.isEmpty) Piece(c, '') else for (final m in c.mints) Piece(c, m)];

List<Slot> slotsOf(Iterable<Coin> coins, CountBy by) {
  final pieces = piecesOf(coins);
  if (by == CountBy.yearAndMint) return [for (final p in pieces) Slot(p.key, [p])];
  final groups = <String, List<Piece>>{};
  for (final p in pieces) {
    (groups[p.coin.commemorative ? p.coin.id : 'r-${p.coin.cc}-series-${p.coin.series}-${p.coin.face}'] ??= []).add(p);
  }
  return [for (final g in groups.entries) Slot(g.key, g.value)];
}

/// Fewest made first; those without a figure at the end.
int byMintage(Slot a, Slot b) {
  final x = a.mintage, y = b.mintage;
  if (x == null || y == null) return x == y ? 0 : x == null ? 1 : -1;
  return x.compareTo(y);
}

class Progress {
  Progress(this.have, this.total);
  Progress.of(Iterable<Slot> slots, Map<String, int> owned) : this(slots.where((s) => s.count(owned) > 0).length, slots.length);
  final int have, total;
  double get fraction => total == 0 ? 0 : have / total;
}

/// Our own five classes, by how many were made. [max] is the largest mintage of each; the last has no limit.
enum Rarity {
  veryRare(25000), rare(120000), scarce(500000), uncommon(2000000), common(null);
  const Rarity(this.max);
  final int? max;
}

/// From the mintage alone: a guide, not a price.
Rarity? rarity(int? mintage) => mintage == null ? null : Rarity.values.firstWhere((r) => r.max == null || mintage <= r.max!);

String rarityRange(Rarity r) {
  if (r.max == null) return t('Más de ${number(Rarity.uncommon.max!)}', 'Over ${number(Rarity.uncommon.max!)}');
  if (r == Rarity.values.first) return t('Hasta ${number(r.max!)}', 'Up to ${number(r.max!)}');
  final from = number(Rarity.values[r.index - 1].max! + 1);
  return t('De $from a ${number(r.max!)}', '$from to ${number(r.max!)}');
}

/// The completed sales of a coin on eBay. Only the coin is in the address, nothing about the collector.
Uri salesOf(Slot s) {
  final p = s.pieces.last, mint = s.pieces.length == 1 ? p.mint : '';
  final words = [p.coin.face == 200 ? t('2 euros', '2 euro') : p.coin.face == 100 ? '1 euro' : t(p.coin.face == 1 ? '1 céntimo euro' : '${p.coin.face} céntimos euro', '${p.coin.face} euro cent'), countryName(p.coin.cc), '${p.coin.year}', if (mint.isNotEmpty) mint].join(' ');
  return Uri.https(t('www.ebay.es', 'www.ebay.com'), '/sch/i.html', {'_nkw': words, 'LH_Sold': '1', 'LH_Complete': '1'});
}

String rarityName(Rarity r) => switch (r) {
  Rarity.veryRare => t('Muy rara', 'Very rare'),
  Rarity.rare => t('Rara', 'Rare'),
  Rarity.scarce => t('Escasa', 'Scarce'),
  Rarity.uncommon => t('Poco común', 'Uncommon'),
  Rarity.common => t('Común', 'Common'),
};

const _countries = {
  'AD': ('Andorra', 'Andorra'), 'AT': ('Austria', 'Austria'), 'BE': ('Bélgica', 'Belgium'), 'BG': ('Bulgaria', 'Bulgaria'),
  'CY': ('Chipre', 'Cyprus'), 'DE': ('Alemania', 'Germany'), 'EE': ('Estonia', 'Estonia'), 'ES': ('España', 'Spain'),
  'FI': ('Finlandia', 'Finland'), 'FR': ('Francia', 'France'), 'GR': ('Grecia', 'Greece'), 'HR': ('Croacia', 'Croatia'),
  'IE': ('Irlanda', 'Ireland'), 'IT': ('Italia', 'Italy'), 'LT': ('Lituania', 'Lithuania'), 'LU': ('Luxemburgo', 'Luxembourg'),
  'LV': ('Letonia', 'Latvia'), 'MC': ('Mónaco', 'Monaco'), 'MT': ('Malta', 'Malta'), 'NL': ('Países Bajos', 'Netherlands'),
  'PT': ('Portugal', 'Portugal'), 'SI': ('Eslovenia', 'Slovenia'), 'SK': ('Eslovaquia', 'Slovakia'), 'SM': ('San Marino', 'San Marino'),
  'VA': ('Vaticano', 'Vatican City'),
};
Iterable<String> get countryCodes => _countries.keys;
String countryName(String cc) => _countries[cc] == null ? cc : t(_countries[cc]!.$1, _countries[cc]!.$2);
String mintName(String m) => switch (m) { 'A' => t('A Berlín', 'A Berlin'), 'D' => t('D Múnich', 'D Munich'), 'F' => 'F Stuttgart', 'G' => 'G Karlsruhe', 'J' => t('J Hamburgo', 'J Hamburg'), _ => m };
String countryNameEn(String cc) => _countries[cc]?.$2 ?? cc;
String flag(String cc) => String.fromCharCodes(cc.codeUnits.map((c) => 0x1F1E6 + c - 65));

/// What a friend gets to see, by file or by ID: which pieces and in what condition. No photos, and nothing of where they came from.
class SharedCollection {
  SharedCollection({required this.owner, required this.ownerId, required this.sentAt, required this.pieces, this.grades = const {}});
  static const format = 'euromania-collection', maxBytes = 1000000;
  final String owner;

  /// The same in every file one person sends, so a newer one replaces the older.
  final String ownerId;
  final int sentAt;
  final Map<String, int> pieces;

  /// The condition of each piece, one for each coin held that has it noted.
  final Map<String, List<String>> grades;

  String encode() => jsonEncode({'format': format, 'version': 1, 'owner': owner, 'ownerId': ownerId, 'sentAt': sentAt, 'pieces': pieces, if (grades.isNotEmpty) 'grades': grades});

  /// Null when the text is not one of our files. It comes from outside, so nothing in it is trusted.
  static SharedCollection? decode(String text) {
    if (text.length > maxBytes) return null;
    try {
      final j = jsonDecode(text);
      if (j is! Map || j['format'] != format || j['version'] != 1) return null;
      final id = j['ownerId'] as String, sent = j['sentAt'] as int, pieces = j['pieces'] as Map;
      if (id.trim().isEmpty || sent < 0 || sent > 8640000000000000) return null;
      final name = (j['owner'] as String).replaceAll(RegExp(r'[\x00-\x1f\x7f]'), '').trim();
      return SharedCollection(
        owner: name.isEmpty ? '?' : String.fromCharCodes(name.runes.take(40)),
        ownerId: id.length > 64 ? id.substring(0, 64) : id,
        sentAt: sent,
        pieces: {for (final e in pieces.entries) if (e.key is String && (e.key as String).length <= 100 && e.value is int && e.value > 0 && e.value < 1000) e.key as String: e.value as int},
        grades: j['grades'] is! Map ? const {} : {for (final e in (j['grades'] as Map).entries) if (e.key is String && (e.key as String).length <= 100 && e.value is List)
          e.key as String: [for (final g in (e.value as List).take(999)) if (const {'C', 'UNC', 'BU', 'PP'}.contains(g)) g as String]},
      );
    } on FormatException { return null; } on TypeError { return null; }
  }
}

String daysOf(int n) => n == 1 ? t('1 día', '1 day') : t('$n días', '$n days');
String agoOf(int n) => n <= 0 ? t('hoy', 'today') : t('hace ${daysOf(n)}', '${daysOf(n)} ago');
