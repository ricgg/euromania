import 'dart:convert';

import 'package:euromania/domain.dart';
import 'package:euromania/prices.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _coin = Coin(id: 'c', cc: 'DE', year: 2024, kind: 'comm', en: '175th anniversary of the Paulskirche Constitution', mints: ['A', 'D']);

/// Answers shaped like the ones in Numista's documentation.
Numista fake(List<Uri> asked, {int status = 200, void Function()? onRequest}) => Numista(onRequest: onRequest, MockClient((r) async {
  asked.add(r.url);
  expect(r.headers['Numista-API-Key'], 'k'); expect(r.url.toString(), isNot(contains('k=')));
  final p = r.url.path;
  final body = p.endsWith('/issuers') ? {'count': 2, 'issuers': [{'code': 'etats', 'name': 'German States'}, {'code': 'allemagne', 'name': 'Germany, Federal Republic of'}]}
    : p.endsWith('/types') ? {'count': 3, 'types': [{'id': 1, 'title': '2 Euro (Mecklenburg-Vorpommern)'}, {'id': 2, 'title': '2 Euro (Paulskirche Constitution)'}, {'id': 3, 'title': '2 Euro Cent'}]}
    : p.endsWith('/issues') ? [{'id': 10, 'year': 2024, 'gregorian_year': 2024, 'mint_letter': 'A'}, {'id': 11, 'gregorian_year': 2024, 'mint_letter': 'D', 'comment': 'Proof'}, {'id': 12, 'gregorian_year': 2024, 'mint_letter': 'D'}]
    : {'currency': 'EUR', 'prices': [{'grade': 'xf', 'price': 2}, {'grade': 'unc', 'price': 3.5}]};
  return http.Response.bytes(utf8.encode(jsonEncode(body)), status);
}));

void main() {
  test('finds the coin, its mint and its price', () async {
    final asked = <Uri>[], n = fake(asked);
    final l = await n.candidates('k', _coin);
    expect(l.map((c) => c.id), [2, 1]); expect(isClear(_coin, l), isTrue);
    expect(asked[1].queryParameters['issuer'], 'allemagne');
    final p = await n.price('k', const Piece(_coin, 'D'), l.first);
    expect(asked.last.path, '/v3/types/2/issues/12/prices');
    expect((p.worth('C'), p.worth('BU'), p.worth('PP'), p.worth('')), (2.0, 3.5, null, null));
  });

  test('counts what Numista answers, not what it refuses', () async {
    var n = 0;
    final ok = fake([], onRequest: () => n++), l = await ok.candidates('k', _coin);
    expect(n, 2, reason: 'countries and search');
    await ok.price('k', const Piece(_coin, 'D'), l.first); expect(n, 4);
    final a = await ok.price('k', const Piece(_coin, 'A'), l.first); expect(n, 5, reason: 'the years of a coin are asked once');
    await ok.priceOf('k', l.first, a.issueId!); expect(n, 6); expect(a.issueId, 10);
    await ok.candidates('k', _coin); expect(n, 6, reason: 'and so are those of a year');
    await expectLater(fake([], status: 429, onRequest: () => n++).candidates('k', _coin), throwsA(isA<PriceException>())); expect(n, 6);
  });

  test('the list of countries is asked for once ever', () async {
    final asked = <Uri>[], kept = {'DE': 'allemagne'};
    final n = Numista(MockClient((r) async { asked.add(r.url); return http.Response('{"types":[{"id":2,"title":"2 Euro (Paulskirche)"}]}', 200); }), readIssuer: (cc) => kept[cc]);
    await n.candidates('k', _coin);
    expect(asked.single.queryParameters['issuer'], 'allemagne');
  });

  test('two alike are left to the collector, but the plain coin goes before its variant', () {
    expect(isClear(_coin, [Candidate(1, '2 Euro (Paulskirche)'), Candidate(2, '2 Euro (Constitution)')]), isFalse);
    expect(isClear(_coin, [Candidate(1, '2 Euro (Something else)')]), isFalse);
    expect(isClear(_coin, [Candidate(1, '2 Euro (Paulskirche)'), Candidate(2, '2 Euro (Paulskirche; coloured)')]), isTrue);
  });

  test('Cyprus 2024, as Numista really answers: no need to ask', () async {
    const cyprus = Coin(id: 'x', cc: 'CY', year: 2024, kind: 'comm', en: '20 years since the Accession of Cyprus to the European Union'), ordinary = Coin(id: 'r', cc: 'CY', year: 2024, kind: 'reg');
    final n = Numista(MockClient((r) async => http.Response(jsonEncode(r.url.path.endsWith('/issuers') ? {'issuers': [{'code': 'chypre', 'name': 'Cyprus'}]}
      : {'types': [{'id': 2180, 'title': '2 Euros', 'min_year': 2008, 'max_year': 2025}, {'id': 431867, 'title': '2 Euros (EU Membership)', 'min_year': 2024, 'max_year': 2024}]}), 200)));
    final a = await n.candidates('k', cyprus), b = await n.candidates('k', ordinary);
    expect(a.map((x) => x.id), [431867]); expect(isClear(cyprus, a, alone: true), isTrue); expect(isClear(cyprus, a), isFalse);
    expect(b.map((x) => x.id), [2180]); expect(isClear(ordinary, b, alone: true), isTrue);
  });

  test('Monaco 2007: replicas and trials are not offered', () async {
    const grace = Coin(id: 'm', cc: 'MC', year: 2007, kind: 'comm', en: 'The 25th anniversary of the death of Princess Grace');
    final n = Numista(MockClient((r) async => http.Response(jsonEncode(r.url.path.endsWith('/issuers') ? {'issuers': [{'code': 'monaco', 'name': 'Monaco'}]}
      : {'types': [for (final (id, t) in [(1, '2 Euros (Replica)'), (2, '2 Euros (Probe Trial Essai Coin)'), (3, '2 Euros - Albert II (Grace Kelly)')]) {'id': id, 'title': t, 'min_year': 2007, 'max_year': 2007}]}), 200)));
    final l = await n.candidates('k', grace);
    expect(l.map((x) => x.id), [3]); expect(isClear(grace, l, alone: true), isTrue);
  });

  test('a coin of one\'s own is asked for by its number and year', () async {
    final asked = <Uri>[], n = fake(asked), p = await n.priceIn('k', 2, 2024);
    expect(asked.map((u) => u.path), ['/v3/types/2/issues', '/v3/types/2/issues/10/prices']);
    expect((p.typeId, p.issueId, p.worth('UNC')), (2, 10, 3.5));
    await expectLater(n.priceIn('k', 2, 1999), throwsA(isA<PriceException>().having((e) => e.trouble, 'trouble', Trouble.notFound)));
  });

  test('says what went wrong', () async {
    Future<Trouble?> trouble(int status, [String key = 'k']) async { try { await fake([], status: status).candidates(key, _coin); return null; } on PriceException catch (e) { return e.trouble; } }
    expect(await trouble(200, ''), Trouble.noKey); expect(await trouble(401), Trouble.badKey); expect(await trouble(429), Trouble.quota); expect(await trouble(500), Trouble.unexpected);
    final odd = Numista(MockClient((_) async => http.Response('[]', 200)));
    await expectLater(odd.candidates('k', _coin), throwsA(isA<PriceException>()));
  });
}
