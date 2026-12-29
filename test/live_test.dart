import 'dart:convert';

import 'package:euromania/domain.dart';
import 'package:euromania/live.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final mine = SharedCollection(owner: 'Ana', ownerId: 'o', sentAt: 5, pieces: {'a': 2}, grades: {'a': ['BU', 'C']});

/// A stand-in for Firebase that keeps what it is sent.
class Fake {
  final docs = <String, Map>{};
  final paths = <String>[];
  String? token;
  bool lost = false, down = false;
  late final live = Live(MockClient(answer), readToken: () async => token, writeToken: (v) async => token = v);

  Future<http.Response> answer(http.Request r) async {
    paths.add('${r.method} ${r.url.path}');
    if (down) throw http.ClientException('no network');
    http.Response ok(Object o) => http.Response(jsonEncode(o), 200);
    if (r.url.path.endsWith('accounts:signUp')) return ok({'localId': 'u', 'idToken': 't', 'refreshToken': 'r', 'expiresIn': '3600'});
    if (r.url.path == '/v1/token') return lost ? http.Response('{}', 400) : ok({'user_id': 'u', 'id_token': 't', 'refresh_token': 'r', 'expires_in': '3600'});
    if (r.url.path.endsWith(':commit')) {
      expect(r.headers['Authorization'], 'Bearer t');
      final w = jsonDecode(r.body)['writes'][0]['update'] as Map;
      docs[(w['name'] as String).split('/').last] = w['fields'] as Map;
      return ok({});
    }
    final name = r.url.pathSegments.last;
    if (r.method == 'DELETE') { docs.remove(name); return ok({}); }
    return docs[name] == null ? http.Response('{}', 403) : ok({'fields': docs[name]});
  }
}

void main() {
  test('an ID is read however it is typed', () {
    final id = ShareId.random();
    expect('$id', matches(RegExp(r'^([0-9A-Z]{5}-){3}[0-9A-Z]{5}$')));
    expect('${ShareId.parse(' ${'$id'.toLowerCase().replaceAll('-', ' ')}\n')}', '$id');
    expect('${ShareId.parse('oooooiiiiilllll00000')}', '00000-11111-11111-00000');
    for (final bad in ['', 'ABC', '$id-1', 'UUUUU-UUUUU-UUUUU-UUUUU']) { expect(ShareId.parse(bad), isNull); }
  });

  test('what is sealed opens only with its ID, and says nothing outside', () async {
    final id = ShareId.random(), data = await id.seal(mine), back = (await id.unseal(data))!;
    expect(back.encode(), mine.encode());
    expect(await ShareId.random().unseal(data), isNull);
    final bytes = base64Decode(data); bytes[20] ^= 1;
    expect(await id.unseal(base64Encode(bytes)), isNull); expect(await id.unseal('hello'), isNull); expect(await id.unseal(''), isNull);
    expect(await id.name(), matches(RegExp(r'^[0-9a-f]{64}$'))); expect((await id.name()).toUpperCase(), isNot(contains('$id'.replaceAll('-', ''))));
  });

  test('shared, updated, followed and taken down', () async {
    final f = Fake(), id = ShareId.random();
    await f.live.publish(id, mine, first: true);
    expect((await f.live.fetch(id))!.pieces, {'a': 2});
    await f.live.publish(id, SharedCollection(owner: 'Ana', ownerId: 'o', sentAt: 6, pieces: {'a': 2, 'b': 1}));
    expect((await f.live.fetch(id))!.pieces, {'a': 2, 'b': 1});
    expect(f.docs.length, 1); expect(jsonEncode(f.docs), isNot(contains('Ana'))); expect(f.paths.join(), isNot(contains('$id')));
    expect(await f.live.fetch(ShareId.random()), isNull);
    await f.live.remove(id); expect(await f.live.fetch(id), isNull);
  });

  test('the phone keeps its user, and says when it is lost or there is no network', () async {
    final f = Fake()..token = 'r', id = ShareId.random();
    await f.live.publish(id, mine); expect(f.paths.first, 'POST /v1/token');
    await expectLater((Fake()..token = 'r'..lost = true).live.publish(id, mine), throwsA(isA<LostUserException>()));
    await expectLater(Fake().live.publish(id, mine), throwsA(isA<LostUserException>()));
    await expectLater((Fake()..down = true).live.fetch(id), throwsA(isA<LiveException>()));
  });
}
