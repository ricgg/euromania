import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'coin_crop.dart';
import 'domain.dart';

/// Shows where the coin was found in a photo, to put it right if need be. Gives back the photo to keep: the coin alone, or the one it was given when it is to stay as it is. Null when it is left.
class CropPage extends StatefulWidget {
  const CropPage(this.path, {super.key, this.find = _find, this.cut = _cut});
  final String path;
  final Future<Found?> Function(String path) find;
  final Future<bool> Function((String, String, Circle)) cut;
  static Future<Found?> _find(String path) => compute(findCoin, path);
  static Future<bool> _cut((String, String, Circle) job) => compute(cropCoin, job);
  @override
  State<CropPage> createState() => _CropPageState();
}

class _CropPageState extends State<CropPage> {
  Found? found;
  Circle? circle;
  bool busy = true;

  /// The circle when the fingers came down.
  late Circle start;
  late Offset touched;

  @override
  void initState() { super.initState(); look(); }

  Future<void> look() async {
    Found? f;
    try { f = await widget.find(widget.path); } catch (_) { /* It stays as it is. */ }
    if (!mounted) return;
    if (f == null) { Navigator.pop(context, widget.path); return; }
    setState(() { found = f; busy = false; circle = f!.coin ?? Circle(f.width / 2, f.height / 2, least * 0.4); });
  }

  double get least => min(found!.width, found!.height).toDouble();
  void put(double x, double y, double r) => setState(() => circle = Circle(x.clamp(0, found!.width.toDouble()), y.clamp(0, found!.height.toDouble()), r.clamp(least * 0.08, least * 0.6)));

  Future<void> done() async {
    setState(() => busy = true);
    final navigator = Navigator.of(context), messenger = ScaffoldMessenger.of(context), to = '${widget.path}.${DateTime.now().microsecondsSinceEpoch}.jpg';
    var good = false;
    try { good = await widget.cut((widget.path, to, circle!)); } catch (_) { /* Told below. */ }
    if (good) { navigator.pop(to); return; }
    if (mounted) setState(() => busy = false);
    messenger.showSnackBar(SnackBar(content: Text(t('No se ha podido recortar. Puedes dejarla como está.', 'It could not be cropped. You can keep it as it is.'))));
  }

  @override
  Widget build(BuildContext context) {
    final f = found, c = circle, text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(t('Recortar la moneda', 'Crop the coin'))),
      body: SafeArea(child: f == null || c == null ? Center(child: Column(mainAxisSize: MainAxisSize.min, spacing: 16, children: [const CircularProgressIndicator(), Text(t('Buscando la moneda…', 'Looking for the coin…'))])) : Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 12), child: Text(f.coin == null
          ? t('No veo bien el borde. Pon el círculo sobre la moneda: muévelo con un dedo y cambia su tamaño con dos o con la barra.', 'I cannot make out the edge. Put the circle on the coin: move it with one finger and size it with two or with the bar.')
          : t('Si el círculo no coincide con el borde, muévelo con un dedo y cambia su tamaño con dos o con la barra.', 'If the circle does not match the edge, move it with one finger and size it with two or with the bar.'), style: text.bodyMedium)),
        Expanded(child: LayoutBuilder(builder: (context, box) {
          final k = min(box.maxWidth / f.width, box.maxHeight / f.height);
          return Center(child: SizedBox(width: f.width * k, height: f.height * k, child: GestureDetector(
            onScaleStart: busy ? null : (d) { start = circle!; touched = d.localFocalPoint; },
            onScaleUpdate: busy ? null : (d) => put(start.x + (d.localFocalPoint.dx - touched.dx) / k, start.y + (d.localFocalPoint.dy - touched.dy) / k, start.r * d.scale),
            child: Stack(fit: StackFit.expand, children: [
              Image.file(File(widget.path), fit: BoxFit.fill, errorBuilder: (_, _, _) => const ColoredBox(color: Colors.black26)),
              CustomPaint(painter: _Ring(Offset(c.x * k, c.y * k), c.r * k)),
              if (busy) const Center(child: CircularProgressIndicator()),
            ]))));
        })),
        Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: Slider(value: c.r, min: least * 0.08, max: least * 0.6, onChanged: busy ? null : (r) => put(c.x, c.y, r), semanticFormatterCallback: (r) => t('Tamaño ${(r / least * 200).round()} %', 'Size ${(r / least * 200).round()}%'))),
        Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 12), child: Row(spacing: 12, children: [
          Expanded(child: OutlinedButton(onPressed: busy ? null : () => Navigator.pop(context, widget.path), child: FittedBox(fit: BoxFit.scaleDown, child: Text(t('Dejar como está', 'Keep as it is'))))),
          Expanded(child: FilledButton(onPressed: busy ? null : done, child: FittedBox(fit: BoxFit.scaleDown, child: Text(t('Recortar', 'Crop'))))),
        ])),
      ])),
    );
  }
}

class _Ring extends CustomPainter {
  const _Ring(this.at, this.r);
  final Offset at;
  final double r;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    canvas.drawPath(Path()..fillType = PathFillType.evenOdd..addRect(Offset.zero & size)..addOval(Rect.fromCircle(center: at, radius: r)), Paint()..color = const Color(0x99000000));
    canvas.drawCircle(at, r, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.5..color = Colors.white);
  }
  @override
  bool shouldRepaint(_Ring old) => old.at != at || old.r != r;
}
