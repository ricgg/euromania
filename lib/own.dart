import 'dart:convert';

import 'domain.dart';
import 'items.dart';

/// A collection the user makes: pesetas, silver, another country. Apart from the euro album: it does not count in its progress or analytics, and it is not shared.
class OwnCollection {
  const OwnCollection(this.id, this.name, this.added);
  OwnCollection.fromRow(Map<String, Object?> r) : this(r['id'] as String, r['name'] as String, r['added'] as int);
  final String id, name;
  final int added;
  OwnCollection renamed(String name) => OwnCollection(id, name, added);
  Map<String, Object?> toRow() => {'id': id, 'name': name, 'added': added};
}

/// A coin the user describes. Only its name is needed. With a [count] of 0 it is one they are looking for.
class OwnCoin {
  const OwnCoin(this.id, this.collection, this.added, this.name, {this.country = '', this.year = '', this.mint = '', this.metal = '', this.weight = '', this.fineness = '', this.grade = '', this.from = '', this.when = '', this.place = '', this.note = '',
    this.count = 1, this.value, this.numista, this.photos = const []});

  factory OwnCoin.fromRow(Map<String, Object?> r) {
    final d = jsonDecode(r['data'] as String) as Map<String, Object?>;
    String s(String k) => d[k] as String? ?? '';
    return OwnCoin(r['id'] as String, r['collection'] as String, r['added'] as int, s('name'), country: s('country'), year: s('year'), mint: s('mint'), metal: s('metal'), weight: s('weight'), fineness: s('fineness'), grade: s('grade'),
      from: s('from'), when: s('when'), place: s('place'), note: s('note'), count: d['count'] as int? ?? 1, value: (d['value'] as num?)?.toDouble(), numista: d['numista'] as int?, photos: List<String>.from(d['photos'] as List? ?? const []));
  }

  final String id, collection, name, country, year, mint, metal, weight, fineness, grade, from, when, place, note;
  final int added, count;

  /// What one is worth in euros, as the user reckons it or, with a [numista], as last asked there.
  final double? value;

  /// Its number in Numista's catalogue, for its value to be kept up to date.
  final int? numista;

  /// The first one is its face.
  final List<String> photos;

  OwnCoin withPhotos(List<String> photos) => _with(photos, value);
  OwnCoin withValue(double value) => _with(photos, value);
  OwnCoin _with(List<String> photos, double? value) => OwnCoin(id, collection, added, name, country: country, year: year, mint: mint, metal: metal, weight: weight, fineness: fineness, grade: grade, from: from, when: when, place: place, note: note, count: count, value: value, numista: numista, photos: photos);

  int? get yearNumber => yearIn(year);
  double get worth => (value ?? 0) * count;
  String get summary => [country, year, mint, metals[metal] ?? '', grades[grade] ?? ''].where((x) => x.isNotEmpty).join(' · ');
  bool matches(String query) { final text = fold([name, country, year, mint, metals[metal] ?? '', note].join(' ')); return fold(query).split(RegExp(r'\s+')).every(text.contains); }

  Map<String, Object?> toRow() => {'id': id, 'collection': collection, 'added': added, 'data': jsonEncode({'name': name, 'country': country, 'year': year, 'mint': mint, 'metal': metal, 'weight': weight, 'fineness': fineness, 'grade': grade,
    'from': from, 'when': when, 'place': place, 'note': note, 'count': count, 'value': value, 'numista': numista, 'photos': photos})};
}

Map<String, String> get metals => {'silver': t('Plata', 'Silver'), 'gold': t('Oro', 'Gold'), 'copper': t('Cobre o bronce', 'Copper or bronze'), 'nickel': t('Níquel', 'Nickel'), 'aluminium': t('Aluminio', 'Aluminium'), 'two': t('Bimetálica', 'Bimetallic')};

enum OwnOrder { added, year, name, value }

List<OwnCoin> sorted(Iterable<OwnCoin> coins, OwnOrder by) {
  int newest(OwnCoin a, OwnCoin b) => b.added - a.added;
  // Those without a number go last.
  int year(OwnCoin c) => c.yearNumber ?? 1 << 40;
  return [...coins]..sort((a, b) {
    final d = switch (by) { OwnOrder.added => 0, OwnOrder.year => year(a).compareTo(year(b)), OwnOrder.name => fold(a.name).compareTo(fold(b.name)), OwnOrder.value => b.worth.compareTo(a.worth) };
    return d != 0 ? d : newest(a, b);
  });
}

/// Years are written by hand: "1957 (*75)", "s. XIX".
int? yearIn(String text) => int.tryParse(RegExp(r'\d+').firstMatch(text)?[0] ?? '');

/// The number of a coin in Numista, alone or in the address of its page: "306975", "N# 306975", "https://en.numista.com/306975".
int? parseNumista(String text) {
  final m = RegExp(r'^(?:n?#?\s*|https?://(?:\w+\.)?numista\.com/(?:catalogue/pieces)?)(\d{1,9})(?:\.html|/)?$', caseSensitive: false).firstMatch(text.trim());
  final n = int.tryParse(m?[1] ?? '');
  return n == 0 ? null : n;
}

/// An amount as people write it: "12", "12,50", "1.234,5". Null when it is not one.
double? parseAmount(String text) {
  var s = text.replaceAll(RegExp(r'[\s€]'), '');
  if (!RegExp(r'^\d[\d.,]*$').hasMatch(s)) return null;
  final last = s.lastIndexOf(RegExp('[.,]'));
  if (last < 0) return double.tryParse(s);
  final mark = s[last], before = s.substring(0, last), after = s.substring(last + 1);
  // The same mark twice, or a lone one before three digits, only sets the thousands apart.
  if (before.contains(mark) || (after.length == 3 && !before.contains(RegExp('[.,]')) && before != '0')) return double.tryParse(s.replaceAll(RegExp('[.,]'), ''));
  return double.tryParse('${before.replaceAll(RegExp('[.,]'), '')}.$after');
}
