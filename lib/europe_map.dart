import 'dart:convert';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'domain.dart';

/// The outlines in assets/europe.json (tools/build_map.py, from Natural Earth).
class Europe {
  Europe._(this.size, this.shapes, this.dots);

  factory Europe.parse(String text) {
    final j = jsonDecode(text) as Map;
    return Europe._(Size((j['width'] as num).toDouble(), (j['height'] as num).toDouble()), {
      for (final e in (j['shapes'] as Map).entries) e.key as String: _path(e.value as List),
    }, {for (final e in (j['dots'] as Map).entries) e.key as String: Offset((e.value[0] as num).toDouble(), (e.value[1] as num).toDouble())});
  }

  static Path _path(List rings) {
    final path = Path();
    for (final r in rings) { path.addPolygon([for (var i = 0; i < r.length; i += 2) Offset((r[i] as num).toDouble(), (r[i + 1] as num).toDouble())], true); }
    return path;
  }

  final Size size;

  /// By country code; those that issue no euros are together under ''.
  final Map<String, Path> shapes;

  /// Where to put the dot of those too small to see.
  final Map<String, Offset> dots;

  /// The country at [p], in the map's own units. A dot is found from [reach] away: a finger is wider than Monaco.
  String? at(Offset p, double reach) {
    final near = dots.entries.where((e) => (e.value - p).distance <= reach).toList()..sort((a, b) => (a.value - p).distance.compareTo((b.value - p).distance));
    return near.firstOrNull?.key ?? shapes.entries.where((e) => e.key.isNotEmpty && e.value.contains(p)).firstOrNull?.key;
  }
}

/// Up to five classes, each wider than the one before, the last ending at the largest count. Equal ones would leave
/// all but one country looking alike: Germany has five mints, and so five times the coins.
List<(int, int)> classesOf(int most) {
  final n = min(5, most), ends = <int>[];
  for (var i = 1; i <= n; i++) { ends.add(i == n ? most : max((ends.lastOrNull ?? 0) + 1, most <= 5 ? i : pow(most, i / n).ceil())); }
  return [for (final (i, end) in ends.indexed) (i == 0 ? 1 : ends[i - 1] + 1, end)];
}

/// One hue, from little to a lot: towards the dark on a light theme and towards the light on a dark one.
List<Color> _ramp(bool dark, int n) {
  final all = dark ? const [Color(0xFF2E4672), Color(0xFF3F639F), Color(0xFF5682CD), Color(0xFF7FA8F2), Color(0xFFBDD3FB)]
    : const [Color(0xFFBFD3F2), Color(0xFF8FB0E4), Color(0xFF5E8BD3), Color(0xFF2A5DB0), Color(0xFF17346B)];
  return [for (var i = 1; i <= n; i++) all[(i / n * 5).round() - 1]];
}

/// How many coins I have from each country. Touching one, on the map or in the list below, reads it out.
class EuropeMap extends StatefulWidget {
  const EuropeMap(this.europe, this.counts, this.detail, {super.key});
  final Europe europe;
  final Map<String, int> counts;

  /// What more to say of a country once it is picked.
  final String Function(String cc) detail;
  @override
  State<EuropeMap> createState() => _EuropeMapState();
}

class _EuropeMapState extends State<EuropeMap> {
  String? picked;

  static String _coins(int n) => n == 0 ? t('ninguna moneda', 'no coins') : n == 1 ? t('1 moneda', '1 coin') : t('${number(n)} monedas', '${number(n)} coins');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), dark = theme.brightness == Brightness.dark, counts = widget.counts, most = counts.values.fold(0, max);
    final classes = classesOf(most), ramp = _ramp(dark, classes.length), none = theme.colorScheme.surfaceContainerHighest;
    Color colorOf(String cc) { final n = counts[cc] ?? 0; return n == 0 ? none : ramp[classes.indexWhere((c) => n <= c.$2)]; }
    final ranked = counts.entries.toList()..sort((a, b) => b.value != a.value ? b.value - a.value : fold(countryName(a.key)).compareTo(fold(countryName(b.key))));
    Widget swatch(Color c, String text) => Row(mainAxisSize: MainAxisSize.min, spacing: 5, children: [
      Container(width: 14, height: 14, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(4))), Text(text, style: theme.textTheme.bodySmall)]);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
      Text(picked == null ? t('${ranked.length} de 25 países', '${ranked.length} of 25 countries') : '${flag(picked!)} ${countryName(picked!)} · ${_coins(counts[picked] ?? 0)} · ${widget.detail(picked!)}', style: const TextStyle(fontWeight: FontWeight.bold)),
      Semantics(
        label: [t('Mapa de Europa', 'Map of Europe'), for (final e in ranked) '${countryName(e.key)}: ${e.value}'].join('. '),
        child: LayoutBuilder(builder: (_, box) {
          final size = widget.europe.size, scale = box.maxWidth / size.width;
          return GestureDetector(behavior: HitTestBehavior.opaque,
            onTapUp: (e) => setState(() { final cc = widget.europe.at(e.localPosition / scale, 14 / scale); picked = cc == picked ? null : cc; }),
            child: ClipRRect(borderRadius: BorderRadius.circular(12), child: RepaintBoundary(child: CustomPaint(size: size * scale, painter: _MapPainter(widget.europe, {for (final cc in countryCodes) cc: colorOf(cc)},
              land: Color.alphaBlend(theme.colorScheme.onSurface.withValues(alpha: 0.04), theme.colorScheme.surfaceContainer), border: theme.colorScheme.surfaceContainer, ink: theme.colorScheme.onSurface, picked: picked)))));
        })),
      Wrap(spacing: 14, runSpacing: 6, children: [
        swatch(none, t('Ninguna', 'None')), for (final (i, c) in classes.indexed) swatch(ramp[i], c.$1 == c.$2 ? number(c.$1) : '${number(c.$1)}–${number(c.$2)}')]),
      Wrap(spacing: 8, children: [for (final e in ranked) Semantics(label: '${countryName(e.key)}, ${_coins(e.value)}', excludeSemantics: true, button: true, selected: picked == e.key, child: ChoiceChip(
        label: Text('${flag(e.key)} ${number(e.value)}'), selected: picked == e.key, showCheckmark: false, onSelected: (on) => setState(() => picked = on ? e.key : null)))]),
    ]);
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.europe, this.colors, {required this.land, required this.border, required this.ink, required this.picked});
  final Europe europe;
  final Map<String, Color> colors;
  final Color land, border, ink;
  final String? picked;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / europe.size.width;
    canvas.scale(scale);
    Paint line(Color c, double width) => Paint()..color = c..style = PaintingStyle.stroke..strokeWidth = width / scale..strokeJoin = StrokeJoin.round;
    for (final e in europe.shapes.entries) {
      canvas..drawPath(e.value, Paint()..color = colors[e.key] ?? land)..drawPath(e.value, line(border, 0.8));
    }
    if (europe.shapes[picked] case final path?) canvas.drawPath(path, line(ink, 1.6));
    for (final e in europe.dots.entries) {
      canvas..drawCircle(e.value, 6.5 / scale, Paint()..color = border)..drawCircle(e.value, 5 / scale, Paint()..color = colors[e.key]!)
        ..drawCircle(e.value, 5 / scale, line(ink.withValues(alpha: e.key == picked ? 1 : 0.35), e.key == picked ? 1.6 : 0.8));
    }
  }

  @override
  bool shouldRepaint(_MapPainter old) => old.picked != picked || old.colors.toString() != colors.toString() || old.ink != ink;
}
