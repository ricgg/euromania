import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:euromania/coin_art.dart';
import 'package:euromania/domain.dart';
import 'package:euromania/update.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

const _url = 'https://github.com/ricgg/euromania/releases/download/v0.3.0/euromania.apk';
String release({String tag = 'v0.3.0', String url = _url, String? digest, int size = 5, bool pre = false}) => jsonEncode({'tag_name': tag, 'draft': false, 'prerelease': pre,
  'assets': [{'name': 'euromania.apk', 'browser_download_url': url, 'size': size, 'digest': digest ?? 'sha256:${sha256.convert(utf8.encode('hello'))}'}]});

class _Bundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(Uint8List.fromList(utf8.encode(key)));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => languageForTests = 'es');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  test('only a proper release of this project is taken', () {
    expect(Release.parse(release())!.version, '0.3.0');
    for (final bad in [release(tag: 'nightly'), release(pre: true), release(digest: 'sha256:abc'), release(url: 'https://example.com/euromania.apk'), release(url: _url.replaceFirst('ricgg', 'other')), '{}', 'nonsense']) { expect(Release.parse(bad), isNull, reason: bad); }
  });

  test('versions are compared by number', () {
    expect(isNewer('0.10.0', '0.9.9'), isTrue); expect(isNewer('1.0.0', '0.9.9'), isTrue); expect(isNewer('0.2.0', '0.2.0'), isFalse); expect(isNewer('0.2.0', '0.2.1'), isFalse); expect(isNewer('0.2.1', '0.2.0+2'), isTrue);
  });

  /// An app at 0.2.0 that finds [json] and downloads [body]. Gives back what it asked Android to install.
  Future<(Updates, List<String>)> run(String json, {String body = 'hello', bool store = false, String answer = 'asked', bool offline = false}) async {
    final dir = await Directory.systemTemp.createTemp('update'), installed = <String>[];
    messenger.setMockMethodCallHandler(Updates.channel, (c) async {
      if (c.method == 'info') return {'version': '0.2.0', 'store': store};
      installed.add(await File(c.arguments as String).readAsString()); return answer;
    });
    addTearDown(() async { messenger.setMockMethodCallHandler(Updates.channel, null); await dir.delete(recursive: true); });
    final u = Updates(folder: () async => dir, client: () => MockClient((r) async => offline ? throw const SocketException('') : r.url.host == 'api.github.com' ? http.Response(json, 200) : http.Response(body, 200)));
    await u.start(); return (u, installed);
  }

  test('a newer version is offered, downloaded and handed to Android', () async {
    final (u, installed) = await run(release());
    expect(u.offered, isTrue); await u.download();
    expect(installed, ['hello']); expect(u.state, UpdateState.ready);
    u.later(); expect(u.offered, isFalse); await u.check(); expect(u.offered, isTrue);
  });

  test('a file that is not the published one is never installed', () async {
    for (final body in ['hellO', 'hell', 'hello and more']) {
      final (u, installed) = await run(release(), body: body);
      await u.download(); expect(installed, isEmpty, reason: body); expect(u.state, UpdateState.failed);
    }
  });

  test('nothing is offered without a newer version, a connection or when a shop looks after it', () async {
    expect((await run(release(tag: 'v0.2.0', url: _url.replaceFirst('0.3.0', '0.2.0')))).$1.state, UpdateState.latest);
    final (off, _) = await run(release(), offline: true); expect(off.offered, isFalse); expect(off.state, UpdateState.idle);
    final (shop, _) = await run(release(), store: true); expect(shop.enabled, isFalse); expect(shop.release, isNull);
  });

  testWidgets('the banner says so, and goes when put off', (tester) async {
    final (u, _) = (await tester.runAsync(() => run(release())))!;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Column(children: [UpdateBanner(u)]))));
    expect(find.text('Hay una versión nueva: 0.3.0'), findsOneWidget); expect(find.text('Actualizar'), findsOneWidget);
    await tester.tap(find.text('Ahora no')); await tester.pumpAndSettle(); expect(find.text('Actualizar'), findsNothing);
  });

  test('the pictures stay on the phone when a later version comes without them', () async {
    final dir = await Directory.systemTemp.createTemp('coins'); addTearDown(() async { pictures = {}; keptPictures = {}; await dir.delete(recursive: true); });
    pictures = {'assets/coins/a.webp', 'assets/coins/b.webp'}; await copyPictures(dir, _Bundle());
    pictures = {}; keptPictures = {}; await keepPictures(dir, _Bundle());
    expect(keptPictures.keys, unorderedEquals(['a.webp', 'b.webp'])); expect(await keptPictures['a.webp']!.readAsString(), 'assets/coins/a.webp');
  });

  test('pictures come from a file, and only pictures', () async {
    final dir = await Directory.systemTemp.createTemp('pack'); addTearDown(() async { keptPictures = {}; await dir.delete(recursive: true); });
    final webp = [...'RIFF'.codeUnits, 0, 0, 0, 0, ...'WEBP'.codeUnits, 1, 2, 3], zip = Archive();
    for (final (name, data) in [('coins/r-es-1999-50c.webp', webp), ('../../c-2007-mc.webp', webp), ('evil.webp', webp), ('r-es-1999.webp', [1, 2, 3]), ('r-es-1999.txt', webp)]) { zip.addFile(ArchiveFile.bytes(name, data)); }
    expect(await addPictures(dir, ZipEncoder().encodeBytes(zip)), 2);
    expect(keptPictures.keys, unorderedEquals(['r-es-1999-50c.webp', 'c-2007-mc.webp'])); expect(await dir.list().length, 2);
    expect(await addPictures(dir, Uint8List.fromList([1, 2, 3])), 0);
  });
}
