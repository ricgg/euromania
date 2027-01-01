import 'dart:io';

import 'package:euromania/domain.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final coins = parseCatalogue(File('assets/catalogue.json').readAsStringSync());
  final german = coins.firstWhere((c) => c.cc == 'DE' && c.kind == 'comm');
  final spanish = coins.where((c) => c.cc == 'ES' && !c.commemorative).toList();

  test('the catalogue is sound', () {
    expect({for (final c in coins) c.id}.length, coins.length);
    expect({for (final c in coins) c.cc}.length, 25);
    for (final c in coins) {
      expect(countryName(c.cc), isNot(c.cc));
      expect(c.year, inInclusiveRange(1999, 2026));
      expect(c.mintage ?? 1, greaterThan(0));
      if (c.commemorative) { expect(c.es, isNotEmpty, reason: c.id); expect(c.en, isNotEmpty); } else { expect(c.series, isNotNull, reason: c.id); }
    }
    expect({for (final y in [2007, 2009, 2012, 2015, 2022]) y: coins.where((c) => c.kind == 'joint' && c.year == y).length}, {2007: 13, 2009: 16, 2012: 18, 2015: 19, 2022: 19});
  });

  test('joint issues have their own title and do not hide the coin before them', () {
    const old = {2007: 'portuguese-presidency-of-the-european-union', 2009: 'federal-state-of-saarland', 2012: 'burgos-cathedral-unesco-world-heritage-series', 2015: '200th-anniversary-of-the-birth-of-ludovit-stur', 2022: '200-years-from-the-first-greek-constitution'};
    const joint = {2007: ('Tratado de Roma', 'Treaty of Rome'), 2009: ('Unión Económica y Monetaria', 'Economic and Monetary Union'), 2012: ('Diez años de billetes y monedas en euros', 'Ten years of the euro'), 2015: ('bandera de la UE', 'EU flag'), 2022: ('programa Erasmus', 'Erasmus programme')};
    const own = {2007: ('PT', 'Presidencia portuguesa', 'Portuguese Presidency', 2000000), 2009: ('DE', 'Sarre', 'Saarland', 30000000), 2012: ('ES', 'Catedral de Burgos', 'Burgos Cathedral', 8000000), 2015: ('SK', 'Štúr', 'Štúr', 1000000), 2022: ('GR', 'Constitución griega', 'Greek Constitution', 750000)};
    for (final y in joint.keys) {
      for (final c in coins.where((c) => c.kind == 'joint' && c.year == y)) {
        expect(c.es, contains(joint[y]!.$1), reason: c.id); expect(c.en, contains(joint[y]!.$2), reason: c.id);
        // Collections, backups and pictures already name them so: another id would lose those coins.
        expect(c.id, 'c-$y-${c.cc.toLowerCase()}-${old[y]}');
      }
      final (cc, es, en, mintage) = own[y]!;
      final c = coins.singleWhere((c) => c.id == 'c-$y-${cc.toLowerCase()}-${old[y]}-2');
      expect((c.cc, c.year, c.kind, c.mintage), (cc, y, 'comm', mintage)); expect(c.es, contains(es)); expect(c.en, contains(en)); expect(c.descEs, isNotEmpty);
    }
  });

  test('one German mint fills the design but only one of the five mint gaps', () {
    final owned = {Piece(german, 'D').key: 1};
    final a = Progress.of(slotsOf([german], CountBy.design), owned), b = Progress.of(slotsOf([german], CountBy.yearAndMint), owned);
    expect((a.have, a.total), (1, 1)); expect((b.have, b.total), (1, 5));
  });

  test('ordinary coins group by national side', () => expect(slotsOf(spanish.where((c) => c.face == 200), CountBy.design).map((s) => s.years.first), [1999, 2010, 2015]));

  test('a series is its eight coins, each with its own name and value', () {
    final sets = yearSetsOf(coins), one = sets.firstWhere((s) => s.cc == 'ES' && s.year == 2005);
    expect([for (final p in one.pieces) p.coin.face], seriesFaces); expect(one.have({one.pieces.first.key: 2, one.pieces.last.key: 1}), 2);
    expect(one.complete({for (final p in one.pieces) p.key: 1}), isTrue); expect(one.complete({}), isFalse);
    expect({for (final p in one.pieces) p.code}, hasLength(8)); expect(one.pieces.first.code, '2005 ES'); expect(one.pieces[2].code, '2005 ES 50c');
    expect([for (final p in one.pieces) faceOf(p.key)], [2, 1, .5, .2, .1, .05, .02, .01]);
    expect(sets.where((s) => s.cc == 'DE' && s.year == 2002).map((s) => s.mint), ['A', 'D', 'F', 'G', 'J']); expect(faceOf('r-de-2002-50c@J'), .5); expect(faceOf('c-2010-es-something-50c'), 2);
    expect(sets.every((s) => s.pieces.length <= 8), isTrue);
    final fifty = Slot('x', [one.pieces[2]]); expect(fifty.matches('españa 50 centimos 2005'), isTrue); expect(fifty.matches('españa 20 centimos'), isFalse);
    expect('${salesOf(fifty)}', contains('50+euro+cent+Spain+2005'));
  });

  test('both ways of counting cover the same pieces', () {
    List<String> keys(CountBy by) => [for (final s in slotsOf(coins, by)) for (final p in s.pieces) p.key]..sort();
    expect(keys(CountBy.design), keys(CountBy.yearAndMint));
    expect(keys(CountBy.design).toSet().length, keys(CountBy.design).length);
  });

  test('different years of a design are not repeated', () {
    final s = slotsOf(spanish, CountBy.design).first, a = s.pieces[0].key, b = s.pieces[1].key;
    expect(s.shown(Show.repeated, {a: 1, b: 1}), isFalse);
    expect(s.shown(Show.repeated, {a: 2}), isTrue);
    expect(s.shown(Show.missing, {}), isTrue);
  });

  test('search ignores accents and word order', () {
    final s = Slot('x', [const Piece(Coin(id: 'x', cc: 'ES', year: 2010, kind: 'comm', es: 'Mezquita de Córdoba', en: 'Mosque'), '')]);
    expect(s.matches('2010 cordoba'), isTrue); expect(s.matches(''), isTrue); expect(s.matches('cordoba 2011'), isFalse);
  });

  test('rarity follows mintage', () { expect(rarity(7000), Rarity.veryRare); expect(rarity(30000000), Rarity.common); expect(rarity(null), isNull); });

  test('the rarity classes leave no gap', () {
    languageForTests = 'es'; addTearDown(() => languageForTests = null);
    for (final r in Rarity.values.where((r) => r.max != null)) { expect(rarity(r.max), r); expect(rarity(r.max! + 1), Rarity.values[r.index + 1]); }
    expect(Rarity.values.map(rarityRange), ['Hasta 25.000', 'De 25.001 a 120.000', 'De 120.001 a 500.000', 'De 500.001 a 2.000.000', 'Más de 2.000.000']);
  });

  test('by rarity the fewest come first and the unknown last', () {
    final l = slotsOf(coins, CountBy.yearAndMint)..sort(byMintage), known = [for (final s in l) ?s.mintage];
    expect(l.first.coin.id, startsWith('r-si-')); expect(coins.firstWhere((c) => c.id == 'r-va-2002').mintage, isNull); expect(l.take(known.length).every((s) => s.mintage != null), isTrue);
    for (var i = 1; i < known.length; i++) { expect(known[i], greaterThanOrEqualTo(known[i - 1])); }
    expect(slotsOf(spanish, CountBy.design).first.mintage, isNull);
    expect(slotsOf([german], CountBy.yearAndMint).first.mintage, german.mintage);
  });

  test('the sales link names the coin and asks for completed sales', () {
    languageForTests = 'es'; addTearDown(() => languageForTests = null);
    final u = salesOf(slotsOf([german], CountBy.yearAndMint).first);
    expect(u.host, 'www.ebay.es'); expect(u.queryParameters, {'_nkw': '2 euros Alemania ${german.year} A', 'LH_Sold': '1', 'LH_Complete': '1'});
  });

  test('a shared collection survives the trip', () {
    final c = SharedCollection.decode(SharedCollection(owner: 'Ana', ownerId: 'id', sentAt: 5, pieces: {'a': 2}).encode())!;
    expect((c.owner, c.ownerId, c.sentAt), ('Ana', 'id', 5)); expect(c.pieces, {'a': 2});
  });

  test('strange files are refused or cleaned', () {
    for (final bad in ['hello', '{}', '[]', 'null', '{"format":"euromania-collection","version":1}', 'x' * (SharedCollection.maxBytes + 1)]) { expect(SharedCollection.decode(bad), isNull); }
    final c = SharedCollection.decode(SharedCollection(owner: '\u0000${'a' * 99}', ownerId: 'id', sentAt: 0, pieces: {'a': -1, 'b': 5000, 'c': 1}).encode())!;
    expect(c.owner.length, 40); expect(c.pieces, {'c': 1});
  });
}
