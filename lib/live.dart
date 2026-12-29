import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;

import 'domain.dart';

/// The share ID a collector gives to friends: 20 characters, 100 random bits. Whoever has it can read the collection.
class ShareId {
  ShareId._(this._raw);

  factory ShareId.random() { final r = Random.secure(); return ShareId._(List.generate(20, (_) => _alphabet[r.nextInt(32)]).join()); }

  /// Accepts it as people type it: any case, with or without dashes, O for 0 and I or L for 1. Null when it is not one.
  static ShareId? parse(String text) {
    final s = text.toUpperCase().replaceAll(RegExp(r'[\s\-–—]'), '').replaceAll('O', '0').replaceAll(RegExp('[IL]'), '1');
    return RegExp('^[$_alphabet]{20}\$').hasMatch(s) ? ShareId._(s) : null;
  }

  static const _alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
  final String _raw;

  @override
  String toString() => [for (var i = 0; i < 20; i += 5) _raw.substring(i, i + 5)].join('-');

  Future<List<int>> _derive(String use) async => (await Sha256().hash(utf8.encode('euromania/$use/$_raw'))).bytes;

  /// Where it is kept. The ID cannot be worked out from it.
  Future<String> name() async => [for (final b in await _derive('name')) b.toRadixString(16).padLeft(2, '0')].join();
  Future<SecretKey> _key() async => SecretKey(await _derive('key'));

  Future<String> seal(SharedCollection c) async {
    final box = await AesGcm.with256bits().encrypt(gzip.encode(utf8.encode(c.encode())), secretKey: await _key());
    return base64Encode(box.concatenation());
  }

  /// Null when it was not sealed with this ID or is not a collection.
  Future<SharedCollection?> unseal(String data) async {
    try {
      final box = SecretBox.fromConcatenation(base64Decode(data), nonceLength: 12, macLength: 16);
      final packed = await AesGcm.with256bits().decrypt(box, secretKey: await _key());
      // Unpacked piece by piece: a small file could hide an enormous one.
      final out = BytesBuilder(copy: false);
      await for (final part in gzip.decoder.bind(Stream.value(packed))) { out.add(part); if (out.length > SharedCollection.maxBytes) return null; }
      return SharedCollection.decode(utf8.decode(out.takeBytes()));
    } on SecretBoxAuthenticationError { return null; } on FormatException { return null; } on ArgumentError { return null; }
  }
}

/// No connection, or the service refused.
class LiveException implements Exception {}

/// This phone's anonymous user is gone, and with it the right to change what it shared.
class LostUserException extends LiveException {}

/// Shared collections in Firestore, over its plain web interface. See firestore.rules for who may do what.
class Live {
  Live(this._client, {required this.readToken, required this.writeToken});
  final http.Client _client;

  /// Where the phone keeps its anonymous user between launches.
  final Future<String?> Function() readToken;
  final Future<void> Function(String) writeToken;

  // Not a secret: it only says which project this is. The rules are what protect the data.
  static const apiKey = 'AIzaSyBS8rqZ5WMqEXIgJdqYTMDYd86M9PFObrc';
  static const _docs = 'projects/euromania-acd25/databases/(default)/documents';
  String? _token, _user;
  DateTime _expires = DateTime(2000);

  Future<http.Response> _send(String method, Uri url, {Object? body, String? token}) async {
    final r = http.Request(method, url)..headers['Content-Type'] = 'application/json';
    if (token != null) r.headers['Authorization'] = 'Bearer $token';
    if (body != null) r.body = jsonEncode(body);
    try { return await http.Response.fromStream(await _client.send(r).timeout(const Duration(seconds: 20))); } catch (_) { throw LiveException(); }
  }

  Future<String> _signIn({required bool create}) async {
    if (_token != null && DateTime.now().isBefore(_expires)) return _token!;
    final saved = await readToken();
    if (saved == null && !create) throw LostUserException();
    final r = saved == null
      ? await _send('POST', Uri.https('identitytoolkit.googleapis.com', '/v1/accounts:signUp', {'key': apiKey}), body: {'returnSecureToken': true})
      : await _send('POST', Uri.https('securetoken.googleapis.com', '/v1/token', {'key': apiKey}), body: {'grant_type': 'refresh_token', 'refresh_token': saved});
    if (saved != null && r.statusCode == 400) throw LostUserException();
    if (r.statusCode != 200) throw LiveException();
    final j = jsonDecode(r.body) as Map;
    _user = (j['localId'] ?? j['user_id']) as String;
    await writeToken((j['refreshToken'] ?? j['refresh_token']) as String);
    _expires = DateTime.now().add(Duration(seconds: int.parse('${j['expiresIn'] ?? j['expires_in']}') - 120));
    return _token = (j['idToken'] ?? j['id_token']) as String;
  }

  Future<void> publish(ShareId id, SharedCollection c, {bool first = false}) async {
    final token = await _signIn(create: first), name = '$_docs/shared/${await id.name()}';
    final r = await _send('POST', Uri.https('firestore.googleapis.com', '/v1/$_docs:commit'), token: token, body: {'writes': [{
      'update': {'name': name, 'fields': {'owner': {'stringValue': _user}, 'data': {'stringValue': await id.seal(c)}}},
      'updateTransforms': [{'fieldPath': 'updated', 'setToServerValue': 'REQUEST_TIME'}],
    }]});
    if (r.statusCode != 200) throw LiveException();
  }

  /// Null when nobody shares with that ID, or not any more.
  Future<SharedCollection?> fetch(ShareId id) async {
    final r = await _send('GET', Uri.https('firestore.googleapis.com', '/v1/$_docs/shared/${await id.name()}'));
    // To those not signed in, what does not exist is answered as forbidden.
    if (r.statusCode == 404 || r.statusCode == 403) return null;
    if (r.statusCode != 200) throw LiveException();
    try { return await id.unseal(jsonDecode(r.body)['fields']['data']['stringValue'] as String); } on TypeError { return null; } on NoSuchMethodError { return null; } on FormatException { return null; }
  }

  Future<void> remove(ShareId id) async {
    final token = await _signIn(create: false);
    final r = await _send('DELETE', Uri.https('firestore.googleapis.com', '/v1/$_docs/shared/${await id.name()}'), token: token);
    if (r.statusCode != 200 && r.statusCode != 404) throw LiveException();
  }
}
