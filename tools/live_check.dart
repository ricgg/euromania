// A pretend friend on the real Firebase project, to try the app against. Run with:
//   flutter test tools/live_check.dart --dart-define=DO=publish|delete|read --dart-define=ID=XXXXX-XXXXX-XXXXX-XXXXX
import 'dart:io';

import 'package:euromania/domain.dart';
import 'package:euromania/live.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() => test('live', () async {
  HttpOverrides.global = null;
  final file = File('${Directory.systemTemp.path}/euromania_friend_token');
  final live = Live(http.Client(), readToken: () async => file.existsSync() ? file.readAsString() : null, writeToken: (v) => file.writeAsString(v));
  const what = String.fromEnvironment('DO'), text = String.fromEnvironment('ID');
  final id = text.isEmpty ? ShareId.random() : ShareId.parse(text)!;
  if (what == 'publish') {
    final coins = parseCatalogue(File('assets/catalogue.json').readAsStringSync()).where((c) => c.cc == 'ES' && c.commemorative);
    await live.publish(id, SharedCollection(owner: 'Amiga de prueba', ownerId: 'x', sentAt: DateTime.now().millisecondsSinceEpoch, pieces: {for (final c in coins) c.id: 2}, grades: {coins.last.id: ['BU', 'C']}), first: true);
    stdout.writeln('PUBLISHED $id ${coins.length}');
  } else if (what == 'delete') { await live.remove(id); if (file.existsSync()) file.deleteSync(); stdout.writeln('DELETED');
  } else { stdout.writeln('READ ${(await live.fetch(id))?.encode()}'); }
});
