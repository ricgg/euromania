import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:material_ui/material_ui.dart';

import 'domain.dart';

/// The coin pictures in this build (see tools/fetch_pictures.py). A coin without one gets our drawing.
Set<String> pictures = {};

/// Those kept on the phone, by file name. The versions on GitHub come without pictures, whose rights are not cleared,
/// so a build that has them leaves a copy here and the updates after it go on showing them.
Map<String, File> keptPictures = {};

String _name(Coin c) => '${c.picture}.webp';
String _asset(Coin c) => 'assets/coins/${_name(c)}';
bool hasPicture(Coin c) => pictures.contains(_asset(c)) || keptPictures.containsKey(_name(c));

/// Finds the kept pictures and, in the background, keeps those of this build that are missing or have changed.
Future<void> keepPictures(Directory folder, AssetBundle bundle) async {
  await folder.create(recursive: true);
  keptPictures = {await for (final f in folder.list()) if (f is File && f.path.endsWith('.webp')) f.uri.pathSegments.last: f};
  unawaited(copyPictures(folder, bundle));
}

/// The pictures inside a zip file, by name. It comes from outside: only small WebP files with a coin's name are taken, whatever folder they say.
Map<String, Uint8List> picturesIn(Uint8List zip) {
  final found = <String, Uint8List>{};
  for (final f in ZipDecoder().decodeBytes(zip).files) {
    final name = f.name.split(RegExp(r'[/\\]')).last;
    if (!f.isFile || f.size > 1000000 || found.length >= 5000 || !RegExp(r'^[cr]-[a-z0-9-]{1,100}\.webp$').hasMatch(name)) continue;
    final b = f.readBytes();
    if (b != null && b.length > 12 && b.length <= 1000000 && String.fromCharCodes(b, 0, 4) == 'RIFF' && String.fromCharCodes(b, 8, 12) == 'WEBP') found[name] = b;
  }
  return found;
}

/// Keeps the pictures of a zip file on the phone and says how many there were.
Future<int> addPictures(Directory folder, Uint8List zip) async {
  final Map<String, Uint8List> found;
  try { found = await compute(picturesIn, zip); } on Object { return 0; }
  for (final e in found.entries) {
    final part = await File('${folder.path}/${e.key}.part').writeAsBytes(e.value);
    // One already shown under that name would stay in memory.
    await FileImage(keptPictures[e.key] ?? part).evict();
    keptPictures[e.key] = await part.rename('${folder.path}/${e.key}');
  }
  return found.length;
}

Future<void> copyPictures(Directory folder, AssetBundle bundle) async {
  for (final a in pictures) {
    final name = a.split('/').last, to = File('${folder.path}/$name');
    try {
      final data = await bundle.load(a);
      if (await to.exists() && await to.length() == data.lengthInBytes) continue;
      // Whole or not at all, should the app be closed half way.
      final part = await File('${to.path}.part').writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), flush: true);
      keptPictures[name] = await part.rename(to.path);
    } on FileSystemException { return; }
  }
}

// Our own drawing, for when there is no picture: the same silver ring, gold core and engraving, with an emblem for its subject.
// It does not copy the national sides, whose designs belong to each issuing country.
IconData _emblem(String motif) => switch (motif) {
  'sport' => Icons.emoji_events, 'music' => Icons.music_note, 'book' => Icons.menu_book, 'science' => Icons.science, 'art' => Icons.palette,
  'nature' => Icons.park, 'animal' => Icons.pets, 'ship' => Icons.sailing, 'church' => Icons.church, 'castle' => Icons.castle,
  'people' => Icons.groups, 'crown' => Icons.workspace_premium, 'flag' => Icons.flag, _ => Icons.auto_awesome,
};

class CoinArt extends StatelessWidget {
  const CoinArt(this.coin, {super.key, this.year});
  final Coin coin;
  final String? year;
  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 1,
    child: pictures.contains(_asset(coin)) ? Image.asset(_asset(coin), filterQuality: FilterQuality.medium, gaplessPlayback: true)
      : keptPictures[_name(coin)] != null ? Image.file(keptPictures[_name(coin)]!, filterQuality: FilterQuality.medium, gaplessPlayback: true)
      : RepaintBoundary(child: CustomPaint(painter: _CoinPainter(coin, year ?? '${coin.year}'))),
  );
}

class _CoinPainter extends CustomPainter {
  _CoinPainter(this.coin, this.year);
  final Coin coin;
  final String year;
  static const _dark = Color(0xFF6B480C), _light = Color(0xFFFFF1C4);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide, r = s / 2, c = size.center(Offset.zero), core = r * 0.7;
    void disc(double radius, List<Color> colors) => canvas.drawCircle(c, radius, Paint()
      ..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors, stops: const [0, 0.35, 0.65, 1]).createShader(Rect.fromCircle(center: c, radius: radius)));
    void line(double radius, Color color, double width) => canvas.drawCircle(c, radius, Paint()..style = PaintingStyle.stroke..color = color..strokeWidth = width);
    void engrave(String text, double height, double y, {IconData? icon}) {
      for (final (color, d) in [(_light, s * 0.006), (_dark, 0.0)]) {
        final p = TextPainter(
          text: TextSpan(text: text, style: TextStyle(fontSize: height, height: 1, color: color, fontWeight: icon == null ? FontWeight.w900 : null, fontFamily: icon?.fontFamily, package: icon?.fontPackage)),
          textDirection: TextDirection.ltr)..layout();
        p.paint(canvas, Offset(c.dx - p.width / 2 + d, y - p.height / 2 + d));
        p.dispose();
      }
    }

    const silver = [Color(0xFFF6F8FA), Color(0xFFB4BCC6), Color(0xFFE9EDF1), Color(0xFF98A1AD)], gold = [Color(0xFFF9DE8D), Color(0xFFDDAE43), Color(0xFFF0CB6C), Color(0xFFC08F2B)];
    const copper = [Color(0xFFF2C3A4), Color(0xFFC98259), Color(0xFFE3A783), Color(0xFFAA6741)];
    final face = coin.face;
    final (ring, middle) = switch (face) { 200 => (silver, gold), 100 => (gold, silver), >= 10 => (gold, gold), _ => (copper, copper) };
    disc(r, ring);
    line(r * 0.985, const Color(0xFF7D8793), s * 0.012);
    final star = Paint()..color = const Color(0xFF66707C);
    for (var i = 0; i < 12; i++) {
      final a = i * pi / 6 - pi / 2, at = c + Offset(cos(a), sin(a)) * (r * 0.85);
      canvas.drawPath(Path()..addPolygon([for (var k = 0; k < 10; k++) at + Offset(cos(-pi / 2 + k * pi / 5), sin(-pi / 2 + k * pi / 5)) * (s * 0.042 * (k.isEven ? 1 : 0.42))], true), star);
    }
    if (face >= 100) { disc(core, middle); line(core, const Color(0xFF9A7224), s * 0.01); }
    if (coin.commemorative) {
      final icon = _emblem(coin.motif);
      engrave(coin.cc, s * 0.088, c.dy - core * 0.70);
      engrave(String.fromCharCode(icon.codePoint), s * 0.37, c.dy, icon: icon);
    } else {
      engrave(coin.cc, s * (face == 200 ? 0.27 : 0.2), c.dy - core * (face == 200 ? 0.08 : 0.3));
      if (face != 200) engrave(faceShort(face), s * 0.17, c.dy + core * 0.2);
    }
    engrave(year, s * (year.length > 4 ? 0.068 : 0.09), c.dy + core * 0.70);
  }

  @override
  bool shouldRepaint(_CoinPainter old) => old.coin != coin || old.year != year;
}

/// The collector's own photo of the coin, cut to a circle.
class CoinPhoto extends StatelessWidget {
  const CoinPhoto(this.file, {super.key});
  final File file;
  @override
  Widget build(BuildContext context) => AspectRatio(aspectRatio: 1, child: ClipOval(child: Image.file(file, fit: BoxFit.cover, cacheWidth: 480, errorBuilder: (_, _, _) => const Icon(Icons.broken_image))));
}
