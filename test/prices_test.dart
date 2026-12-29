import 'dart:convert';

import 'package:euromania/domain.dart';
import 'package:euromania/prices.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _coin = Coin(id: 'c', cc: 'DE', year: 2024, kind: 'comm', en: '175th anniversary of the Paulskirche Constitution', mints: ['A', 'D']);

/// Answers shaped like the ones in Numista's documentation.
Numista fake(List<Uri> asked, {int status = 200}) => Numista(MockClient((r) async {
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

  test('two alike are left to the collector, but the plain coin goes before its variant', () {
    expect(isClear(_coin, [Candidate(1, '2 Euro (Paulskirche)'), Candidate(2, '2 Euro (Constitution)')]), isFalse);
    expect(isClear(_coin, [Candidate(1, '2 Euro (Something else)')]), isFalse);
    expect(isClear(_coin, [Candidate(1, '2 Euro (Paulskirche)'), Candidate(2, '2 Euro (Paulskirche; coloured)')]), isTrue);
  });

  test('says what went wrong', () async {
    Future<Trouble?> trouble(int status, [String key = 'k']) async { try { await fake([], status: status).candidates(key, _coin); return null; } on PriceException catch (e) { return e.trouble; } }
    expect(await trouble(200, ''), Trouble.noKey); expect(await trouble(401), Trouble.badKey); expect(await trouble(429), Trouble.quota); expect(await trouble(500), Trouble.unexpected);
    final odd = Numista(MockClient((_) async => http.Response('[]', 200)));
    await expectLater(odd.candidates('k', _coin), throwsA(isA<PriceException>()));
  });
}
