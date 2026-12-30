import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'domain.dart';

/// What Numista estimates a piece is worth, by grade ("vf", "xf", "unc"…), in euros.
class Price {
  Price(this.typeId, this.title, this.byGrade, this.at, {this.issueId});
  final int typeId;

  /// Numista's number for that year and mint. Knowing it, a new price takes one request.
  final int? issueId;
  final String title;
  final Map<String, double> byGrade;
  final DateTime at;

  /// Days on the calendar since it was asked for: 0 is today.
  int get age {
    final now = DateTime.now();
    // In UTC every day has 24 hours; here two of them do not.
    return DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(at.year, at.month, at.day)).inDays;
  }

  static const grades = ['g', 'vg', 'f', 'vf', 'xf', 'au', 'unc'];

  /// The most worn grades are left out when there are better ones: for these coins they are all worth the same.
  Iterable<String> get shown => byGrade.containsKey('vf') || byGrade.containsKey('xf') ? grades.skip(3) : grades;

  /// For the grade the collector chose. Without one, or for a proof, there is no single figure to give.
  double? worth(String grade) => worthOf(byGrade, grade);
  static double? worthOf(Map<String, double> byGrade, String grade) => switch (grade) { 'C' => byGrade['xf'] ?? byGrade['vf'], 'UNC' || 'BU' => byGrade['unc'], _ => null };
}

/// A coin of Numista's catalogue that may be ours.
class Candidate {
  Candidate(this.id, this.title, {this.severalYears = false});
  final int id;
  final String title;

  /// Made in more than one year, as ordinary coins are and commemoratives are not.
  final bool severalYears;
}

enum Trouble { noKey, badKey, quota, offline, notFound, unexpected }

class PriceException implements Exception {
  PriceException(this.trouble);
  final Trouble trouble;
  String get message => switch (trouble) {
    Trouble.noKey => t('Falta la clave de Numista: ponla en Ajustes', 'The Numista key is missing: add it in Settings'),
    Trouble.badKey => t('Numista no acepta la clave: revísala en Ajustes', 'Numista does not accept the key: check it in Settings'),
    Trouble.quota => t('Se han acabado las consultas gratis de este mes', 'This month\'s free requests are used up'),
    Trouble.offline => t('No hay conexión con Numista', 'Numista cannot be reached'),
    Trouble.notFound => t('Numista no tiene esta moneda con ese año', 'Numista does not have this coin for that year'),
    Trouble.unexpected => t('Numista ha respondido algo inesperado', 'Numista gave an unexpected answer'),
  };
}

/// Numista's API (https://en.numista.com/api/doc/). For a private build with the collector's own key:
/// a published app must keep the key on a server and may not store the prices.
class Numista {
  Numista(this._client, {this.onRequest, this.readIssuer, this.writeIssuer});
  final http.Client _client;

  /// Called for each request Numista answers, which is what its monthly allowance counts.
  final void Function()? onRequest;
  static const allowance = 2000;

  /// Where Numista's code for each country is kept, so that the list is asked for only once ever.
  final String? Function(String cc)? readIssuer;
  final void Function(String cc, String code)? writeIssuer;
  Map<String, String>? _issuers;
  // Answers useful to the next coin: a year's coins and a coin's years. Only while the app runs.
  final _searches = <String, List<Candidate>>{};
  final _issues = <int, List<Map>>{};

  Future<dynamic> _get(String key, String path, [Map<String, String> query = const {}]) async {
    if (key.isEmpty) throw PriceException(Trouble.noKey);
    final http.Response r;
    try {
      r = await _client.get(Uri.https('api.numista.com', '/v3$path', {'lang': 'en', ...query}), headers: {'Numista-API-Key': key}).timeout(const Duration(seconds: 20));
    } catch (_) { throw PriceException(Trouble.offline); }
    if (r.statusCode == 200 || r.statusCode == 404) onRequest?.call();
    switch (r.statusCode) {
      case 200: break;
      case 401 || 403: throw PriceException(Trouble.badKey);
      case 404: throw PriceException(Trouble.notFound);
      case 429: throw PriceException(Trouble.quota);
      default: throw PriceException(Trouble.unexpected);
    }
    try { return jsonDecode(utf8.decode(r.bodyBytes)); } on FormatException { throw PriceException(Trouble.unexpected); }
  }

  Future<T> _read<T>(FutureOr<T> Function() body) async {
    try { return await body(); } on TypeError { throw PriceException(Trouble.unexpected); }
  }

  Future<String> _issuer(String key, String cc) => _read(() async {
    if (readIssuer?.call(cc) case final code?) return code;
    final all = _issuers ??= {for (final i in (await _get(key, '/issuers'))['issuers']) i['code'] as String: fold(i['name'] as String)};
    final name = fold(countryNameEn(cc));
    // "Germany, Federal Republic of" is Germany; "German States" is not.
    final code = all.entries.where((e) => e.value == name).firstOrNull ?? all.entries.where((e) => e.value.startsWith('$name,') || e.value.startsWith('$name (')).firstOrNull;
    if (code == null) throw PriceException(Trouble.notFound);
    writeIssuer?.call(cc, code.key);
    return code.key;
  });

  /// Throws when the key does not work. It asks for the shortest list there is.
  Future<void> check(String key) => _get(key, '/object_types');

  /// The coins of that value, country and year, the likeliest first.
  Future<List<Candidate>> candidates(String key, Coin c) => _read(() async {
    final search = '${c.cc} ${c.year} ${c.commemorative} ${c.face}', kept = _searches[search];
    if (kept != null) return _ranked(c, kept);
    final found = await _get(key, '/types', {'issuer': await _issuer(key, c.cc), 'q': c.face >= 100 ? '${c.face ~/ 100} euro' : '${c.face} euro cent', 'year': '${c.year}', 'count': '100'});
    final list = [for (final x in found['types']) if (_named(c.face).hasMatch(x['title']) && !_notReal.hasMatch(x['title'])) Candidate(x['id'], x['title'], severalYears: (x['max_year'] ?? 0) != (x['min_year'] ?? 0))];
    // The other kind goes, unless that leaves nothing.
    final kind = [for (final x in list) if (c.commemorative ? !x.severalYears && x.title.contains('(') : x.severalYears) x];
    if (kind.isNotEmpty) list.replaceRange(0, list.length, kind);
    if (list.isEmpty) throw PriceException(Trouble.notFound);
    return _ranked(c, _searches[search] = list);
  });

  List<Candidate> _ranked(Coin c, List<Candidate> list) {
    final score = {for (final x in list) x: likeness(c, x.title)};
    return [...list]..sort((a, b) => score[b]!.compareTo(score[a]!));
  }

  Future<Price> price(String key, Piece p, Candidate type) => _ofYear(key, type, p.coin.year, p.mint);

  /// Of a coin known by its number there, as those of one's own collections are.
  Future<Price> priceIn(String key, int type, int year) => _ofYear(key, Candidate(type, ''), year, '');

  Future<Price> _ofYear(String key, Candidate type, int year, String mint) => _read(() async {
    final all = _issues[type.id] ??= [for (final i in await _get(key, '/types/${type.id}/issues')) i as Map];
    final issues = [for (final i in all) if ((i['gregorian_year'] ?? i['year']) == year && (mint.isEmpty || i['mint_letter'] == mint)) i];
    if (issues.isEmpty) throw PriceException(Trouble.notFound);
    // Varieties, proofs and errors carry a comment: the plain coin is the one without.
    final issue = issues.firstWhere((i) => (i['comment'] ?? '') == '', orElse: () => issues.first);
    return priceOf(key, type, issue['id'] as int);
  });

  /// One request, when the year and mint are already known.
  Future<Price> priceOf(String key, Candidate type, int issue) => _read(() async {
    final r = await _get(key, '/types/${type.id}/issues/$issue/prices', {'currency': 'EUR'});
    if (r['currency'] != 'EUR') throw PriceException(Trouble.unexpected);
    return Price(type.id, type.title, {for (final x in r['prices']) x['grade'] as String: (x['price'] as num).toDouble()}, DateTime.now(), issueId: issue);
  });
}

/// How Numista begins the name of a coin of that value.
RegExp _named(int face) => RegExp(face >= 100 ? '^${face ~/ 100} euros?\\b(?! cent)' : '^$face euro cents?\\b', caseSensitive: false);

/// Numista also lists what was never money.
final _notReal = RegExp(r'\b(replica|copy|probe|trial|essai|pattern|fantasy|medal|token|counterfeit)\b', caseSensitive: false);
const _common = {'euro', 'euros', 'the', 'and', 'for', 'from', 'with', 'anniversary', 'years', 'year', 'since', 'birth', 'death', 'first', 'coin'};
Set<String> _words(String s) => {for (final w in fold(s).split(RegExp(r'[^a-z0-9]+'))) if (w.length > 2 && !_common.contains(w)) w};

/// How far a Numista title speaks of the same subject, from 0 to 1. Ordinary coins are named by portrait or map.
double likeness(Coin c, String title) {
  final theirs = _words(title);
  if (!c.commemorative) return theirs.isEmpty || RegExp(r'\bmap\b|portrait|effigy|type', caseSensitive: false).hasMatch(title) ? 1 : 0;
  if (theirs.isEmpty) return 0;
  final subject = _words(c.en ?? ''), all = {...subject, ..._words(c.descEn ?? '')};
  return theirs.map((w) => subject.contains(w) ? 1.0 : all.contains(w) ? 0.6 : 0.0).reduce((a, b) => a + b) / theirs.length;
}

/// Whether the first is clear enough not to ask. A wrong price is worse than a question.
/// [alone] when the catalogue has no other coin of that kind, country and year: then a single answer is the one.
bool isClear(Coin c, List<Candidate> l, {bool alone = false}) {
  if (alone && l.length == 1 && l.first.severalYears != c.commemorative) return true;
  final best = likeness(c, l.first.title), next = l.length < 2 ? 0 : likeness(c, l[1].title);
  return best >= 0.5 && best - next >= 0.3;
}
