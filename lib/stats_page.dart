import 'dart:math';

import 'package:intl/intl.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';

import 'coin_art.dart';
import 'domain.dart';
import 'europe_map.dart';
import 'full_chart_page.dart';
import 'gaps_page.dart';
import 'item_page.dart';
import 'items.dart';
import 'stats.dart';
import 'store.dart';

/// Blue for the potential value and gold for the facial one, checked for colour blindness on both themes.
class _Ink {
  _Ink(BuildContext c) : dark = Theme.of(c).brightness == Brightness.dark, scheme = Theme.of(c).colorScheme, scaler = MediaQuery.textScalerOf(c);
  final bool dark;
  final ColorScheme scheme;
  final TextScaler scaler;
  Color get potential => dark ? const Color(0xFF6F9BEF) : const Color(0xFF2A5DB0);
  Color get facial => dark ? const Color(0xFFC98A1E) : const Color(0xFFB7791F);
  Color get grid => scheme.onSurface.withValues(alpha: 0.12);
  Color get surface => scheme.surfaceContainer;
  TextPainter text(String s, {bool strong = false}) => TextPainter(textDirection: TextDirection.ltr, textScaler: scaler,
    text: TextSpan(text: s, style: TextStyle(fontSize: 11, color: strong ? scheme.onSurface : scheme.onSurfaceVariant)))..layout();
}

String _locale() => isEnglish ? 'en' : 'es';
String _date(DateTime d) => DateFormat.yMMMd(_locale()).format(d);
String _short(double v) => '${v >= 10000 ? NumberFormat.compact(locale: _locale()).format(v) : number(v.round())} €';
String _bucket(Bucket b) => switch (b.unit) { Unit.day => _date(b.start), Unit.month => DateFormat.yMMMM(_locale()).format(b.start), Unit.year => '${b.start.year}' };
String _coins(int n) => n == 1 ? t('1 moneda', '1 coin') : t('${number(n)} monedas', '${number(n)} coins');

class StatsPage extends StatefulWidget {
  const StatsPage(this.store, {super.key, this.now});
  final Store store;

  /// Set only by tests.
  final DateTime? now;
  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  Span picked = Span.year;
  bool all = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('Analíticas', 'Analytics'))),
    body: SafeArea(child: ListenableBuilder(listenable: widget.store, builder: (context, _) {
      final s = widget.store, items = s.items.values.toList(), text = Theme.of(context).textTheme, ink = _Ink(context);
      if (items.isEmpty) return Center(child: Padding(padding: const EdgeInsets.all(32), child: Text(t('Añade monedas a tu colección y aquí verás cuánto vale y cómo crece.', 'Add coins to your collection to see here what it is worth and how it grows.'), textAlign: TextAlign.center)));
      final now = widget.now ?? DateTime.now(), history = valueHistory(items, s.priceLog, now), last = history.last, gain = last.potential - last.facial;
      final spans = spansFor(history.first.day, now), span = spans.contains(picked) ? picked : spans.last;
      final points = since(history, startOf(span, now)), buckets = additions(items, span, now), without = s.worth.without;
      final recent = items.where(isDated).toList()..sort((a, b) => b.added - a.added);
      final undated = items.length - recent.length, byCountry = <String, int>{};
      for (final i in items) { if (s.pieceOf(i.piece) case final p?) byCountry.update(p.coin.cc, (n) => n + 1, ifAbsent: () => 1); }
      Widget title(String a, [String? b]) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(a, style: text.titleMedium?.copyWith(fontWeight: FontWeight.bold)), if (b != null) Text(b, style: text.bodySmall)]);
      Widget tile(String label, String value, String note, [Color? key]) => _Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(spacing: 6, children: [if (key != null) _Key(key), Flexible(child: Text(label, style: text.bodySmall))]),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w600))),
        Text(note, style: text.bodySmall),
      ]));
      return ListView(padding: const EdgeInsets.all(16), children: [
        // One above the other: a large value needs the whole width.
        tile(t('Valor facial', 'Face value'), euros(last.facial), t('${_coins(last.coins)} × 2 €', '${_coins(last.coins)} × €2'), ink.facial),
        const SizedBox(height: 8),
        tile(t('Valor potencial', 'Potential value'), euros(last.potential), gain < 0.005 ? t('Igual que el facial', 'Same as face value') : '+${euros(gain)} (+${number((gain / last.facial * 100).round())} %)', ink.potential),
        if (without > 0) Padding(padding: const EdgeInsets.only(top: 8), child: Material(color: Theme.of(context).colorScheme.secondaryContainer, borderRadius: BorderRadius.circular(16), clipBehavior: Clip.antiAlias, child: ListTile(
          leading: const Icon(Icons.edit_note), trailing: const Icon(Icons.chevron_right),
          title: Text(t('${_coins(without)} sin precio o sin estado', '${_coins(without)} without a price or condition')),
          subtitle: Text(t('${without == 1 ? 'Cuenta' : 'Cuentan'} por sus 2 €. Toca para ${without == 1 ? 'completarla' : 'completarlas'}.', 'Counted as €2 each. Tap to complete.')),
          onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => GapsPage(s)))))),
        const SizedBox(height: 16),
        _Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
          title(t('Cuánto vale mi colección', 'What my collection is worth'), t('Mantén pulsado y desliza para ver un día', 'Press and slide to see a day')),
          _ValueChart(points, key: ValueKey(span)),
          Row(children: [
            Expanded(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [for (final v in Span.values) _RangeChip(v, selected: v == span, onTap: spans.contains(v) ? () => setState(() => picked = v) : null)]))),
            IconButton.filledTonal(tooltip: t('Ampliar el gráfico', 'Expand the chart'), icon: const Icon(Icons.open_in_full, size: 20),
              onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => FullChartPage(s, history, span)))),
          ]),
        ])),
        const SizedBox(height: 8),
        _Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
          title(t('Monedas añadidas', 'Coins added'), switch (buckets.firstOrNull?.unit) { Unit.day => t('Por día', 'By day'), Unit.year => t('Por año', 'By year'), _ => t('Por mes', 'By month') }),
          if (buckets.isEmpty) Text(t('Tus monedas son de antes de que la app apuntara la fecha.', 'Your coins are from before the app noted the date.')) else _AddedChart(buckets, key: ValueKey(span)),
        ])),
        const SizedBox(height: 8),
        _Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
          title(t('Mis monedas por país', 'My coins by country'), t('Toca un país para ver cuántas tienes', 'Touch a country to see how many you have')),
          EuropeMap(s.europe, byCountry, (cc) { final p = Progress.of(s.slots.where((x) => x.coin.cc == cc), s.owned); return t('${number(p.have)} de ${number(p.total)} distintas', '${number(p.have)} of ${number(p.total)} different'); }),
        ])),
        const SizedBox(height: 16),
        title(t('Cuándo las añadí', 'When I added them')),
        for (final i in all ? recent : recent.take(10)) _row(i, text),
        if (!all && recent.length > 10) TextButton(onPressed: () => setState(() => all = true), child: Text(t('Ver las ${number(recent.length)}', 'Show all ${number(recent.length)}'))),
        if (undated > 0) Padding(padding: const EdgeInsets.only(top: 8), child: Text(t('${_coins(undated)} de antes de que la app apuntara la fecha.', '${_coins(undated)} from before the app noted the date.'), style: text.bodySmall)),
        const SizedBox(height: 16),
        Text(t('El valor potencial suma los precios de Numista según el estado de cada moneda, y nunca menos de 2 €. Los precios se guardan desde que los pides; para los días anteriores se usa el primero. Son estimaciones, y el gráfico cuenta las monedas que tienes hoy.',
          'The potential value adds up Numista\'s prices for the condition of each coin, and never less than €2. Prices are kept from when you ask for them; earlier days use the first one. They are estimates, and the chart counts the coins you have today.'), style: text.bodySmall),
      ]);
    })),
  );

  Widget _row(Item i, TextTheme text) {
    final piece = widget.store.pieceOf(i.piece);
    if (piece == null) return const SizedBox();
    final c = piece.coin;
    return ListTile(contentPadding: EdgeInsets.zero, leading: SizedBox(width: 44, child: CoinArt(c)),
      title: Text('${flag(c.cc)} ${countryName(c.cc)} ${c.year}${piece.mint.isEmpty ? '' : ' ${piece.mint}'}'),
      subtitle: Text('${_date(addedOn(i))} · ${c.title}', maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Text(euros(potentialOf(widget.store.prices[i.piece]?.byGrade, i.grade)), style: text.bodyMedium),
      onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ItemPage(widget.store, i.id))));
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainer, borderRadius: BorderRadius.circular(16)), child: child);
}

/// The dot that says which line is which.
class _Key extends StatelessWidget {
  const _Key(this.color);
  final Color color;
  @override
  Widget build(BuildContext context) => Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}

/// A bare chip, boxed when picked and faint when there is no history for it, as in Eraria.
class _RangeChip extends StatelessWidget {
  const _RangeChip(this.span, {required this.selected, required this.onTap});
  final Span span;
  final bool selected;
  final VoidCallback? onTap;

  static String nameOf(Span s) => switch (s) { Span.year => t('1A', '1Y'), Span.five => t('5A', '5Y'), Span.all => t('Máx', 'Max'), _ => s.code };
  static String _spoken(Span s) => switch (s) {
    Span.week => t('7 días', '7 days'), Span.month => t('1 mes', '1 month'), Span.quarter => t('3 meses', '3 months'), Span.half => t('6 meses', '6 months'),
    Span.year => t('1 año', '1 year'), Span.five => t('5 años', '5 years'), Span.all => t('Todo', 'All') };

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(button: true, selected: selected, enabled: onTap != null, label: _spoken(span), excludeSemantics: true, onTap: onTap, child: InkWell(
      onTap: onTap, borderRadius: BorderRadius.circular(10),
      child: Container(constraints: const BoxConstraints(minWidth: 44, minHeight: 44), padding: const EdgeInsets.symmetric(horizontal: 10), alignment: Alignment.center,
        decoration: selected ? BoxDecoration(color: colors.surfaceContainerHighest, borderRadius: BorderRadius.circular(10)) : null,
        child: Text(nameOf(span), style: TextStyle(fontWeight: FontWeight.w500, color: (selected ? colors.onSurface : colors.onSurfaceVariant).withValues(alpha: onTap == null ? 0.4 : 1))))));
  }
}

const _height = 190.0;

/// Eraria's small value chart: two bare lines, with only the highest and lowest figures beside them.
/// Pressing and sliding reads a day out; letting go comes back to the latest.
class _ValueChart extends StatefulWidget {
  const _ValueChart(this.points, {super.key});
  final List<ValuePoint> points;
  @override
  State<_ValueChart> createState() => _ValueChartState();
}

class _ValueChartState extends State<_ValueChart> {
  DateTime? picked;

  /// How things stood on that day: that of the last change before it.
  ValuePoint at(DateTime d) => widget.points.lastWhere((p) => !p.day.isAfter(d), orElse: () => widget.points.first);

  @override
  Widget build(BuildContext context) {
    final ink = _Ink(context), l = widget.points, text = Theme.of(context).textTheme;
    final top = l.map((p) => p.potential).reduce(max), low = l.map((p) => p.facial).reduce(min);
    final right = max(ink.text(_short(top)).width, ink.text(_short(low)).width) + 8;
    final from = l.first.day, days = max(1, l.last.day.difference(from).inHours / 24), shown = picked == null ? l.last : at(picked!), day = picked ?? l.last.day;
    Widget value(Color c, String name, double v) => Text.rich(TextSpan(children: [
      WidgetSpan(alignment: PlaceholderAlignment.middle, child: Padding(padding: const EdgeInsets.only(right: 6), child: _Key(c))),
      TextSpan(text: euros(v), style: const TextStyle(fontWeight: FontWeight.bold)), TextSpan(text: ' $name', style: text.bodySmall),
    ]));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
      // It is the legend as well, so it is always there.
      Text('${_date(day)} · ${_coins(shown.coins)}', style: text.bodySmall),
      Wrap(spacing: 16, runSpacing: 4, children: [value(ink.potential, t('potencial', 'potential'), shown.potential), value(ink.facial, t('facial', 'face'), shown.facial)]),
      Semantics(
        label: t('Valor de la colección, del ${_date(from)} al ${_date(l.last.day)}: potencial de ${euros(l.first.potential)} a ${euros(l.last.potential)}, facial de ${euros(l.first.facial)} a ${euros(l.last.facial)}',
          'Collection value, from ${_date(from)} to ${_date(l.last.day)}: potential from ${euros(l.first.potential)} to ${euros(l.last.potential)}, face from ${euros(l.first.facial)} to ${euros(l.last.facial)}'),
        child: LayoutBuilder(builder: (_, box) {
          void pick(double x) => setState(() { final d = (x / (box.maxWidth - right) * days).round().clamp(0, days.round()); picked = DateTime(from.year, from.month, from.day + d); });
          void release() => setState(() => picked = null);
          return GestureDetector(behavior: HitTestBehavior.opaque,
            onTapDown: (e) => pick(e.localPosition.dx), onTapUp: (_) => release(), onTapCancel: () {},
            onHorizontalDragStart: (e) => pick(e.localPosition.dx), onHorizontalDragUpdate: (e) => pick(e.localPosition.dx), onHorizontalDragEnd: (_) => release(), onHorizontalDragCancel: release,
            onLongPressStart: (e) => pick(e.localPosition.dx), onLongPressMoveUpdate: (e) => pick(e.localPosition.dx), onLongPressEnd: (_) => release(),
            child: CustomPaint(size: Size(box.maxWidth, _height), painter: _ValuePainter(l, ink, right, days.toDouble(), low, top, picked == null ? null : (day, shown))));
        })),
    ]);
  }
}

class _ValuePainter extends CustomPainter {
  _ValuePainter(this.points, this.ink, this.labels, this.days, this.low, this.top, this.picked);
  final List<ValuePoint> points;
  final _Ink ink;
  final double labels, days, low, top;
  final (DateTime, ValuePoint)? picked;

  @override
  void paint(Canvas canvas, Size size) {
    final half = ink.text('0').height / 2, bottom = size.height - half, right = size.width - labels;
    double x(DateTime d) => right * d.difference(points.first.day).inHours / 24 / days;
    double y(double v) => top == low ? size.height / 2 : bottom - (bottom - half) * (v - low) / (top - low);
    for (final v in {top, low}) { final p = ink.text(_short(v)); p.paint(canvas, Offset(size.width - p.width, y(v) - p.height / 2)); }
    if (picked case (final day, _)?) canvas.drawLine(Offset(x(day), 0), Offset(x(day), size.height), Paint()..color = ink.scheme.onSurfaceVariant..strokeWidth = 1);
    // Potential goes first and facial over it, so that where they are equal the lower one is seen.
    for (final (color, value) in [(ink.potential, (ValuePoint p) => p.potential), (ink.facial, (ValuePoint p) => p.facial)]) {
      // Steps: the value holds until the day something changes.
      var level = y(value(points.first));
      final path = Path()..moveTo(x(points.first.day), level);
      for (final p in points.skip(1)) { path.lineTo(x(p.day), level); level = y(value(p)); path.lineTo(x(p.day), level); }
      canvas.drawPath(path, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 1.75..strokeJoin = StrokeJoin.round..strokeCap = StrokeCap.round);
      if (picked case (final day, final p)?) canvas..drawCircle(Offset(x(day), y(value(p))), 6, Paint()..color = ink.surface)..drawCircle(Offset(x(day), y(value(p))), 4, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_ValuePainter old) => true;
}

class _AddedChart extends StatefulWidget {
  const _AddedChart(this.buckets, {super.key});
  final List<Bucket> buckets;
  @override
  State<_AddedChart> createState() => _AddedChartState();
}

class _AddedChartState extends State<_AddedChart> {
  int? picked;
  @override
  Widget build(BuildContext context) {
    final ink = _Ink(context), l = widget.buckets, most = l.map((b) => b.count).reduce(max), step = niceStep(most.toDouble(), whole: true), ceiling = max(step, (most / step).ceil() * step);
    final left = ink.text(number(ceiling.round())).width + 8, total = l.fold(0, (n, b) => n + b.count);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
      Text(picked == null ? t('${_coins(total)} en total', '${_coins(total)} in all') : '${_coins(l[picked!].count)} · ${_bucket(l[picked!])}', style: const TextStyle(fontWeight: FontWeight.bold)),
      Semantics(label: [t('Monedas añadidas', 'Coins added'), for (final b in l) if (b.count > 0) '${_bucket(b)}: ${b.count}'].join('. '), child: LayoutBuilder(builder: (_, box) {
        void pick(double x) => setState(() => picked = ((x - left) / (box.maxWidth - left) * l.length).floor().clamp(0, l.length - 1));
        return GestureDetector(behavior: HitTestBehavior.opaque, onTapDown: (e) => pick(e.localPosition.dx), onHorizontalDragUpdate: (e) => pick(e.localPosition.dx),
          child: CustomPaint(size: Size(box.maxWidth, _height * 0.8), painter: _AddedPainter(l, ink, left, step, ceiling, picked)));
      })),
    ]);
  }
}

class _AddedPainter extends CustomPainter {
  _AddedPainter(this.buckets, this.ink, this.left, this.step, this.ceiling, this.picked);
  final List<Bucket> buckets;
  final _Ink ink;
  final double left, step, ceiling;
  final int? picked;

  @override
  void paint(Canvas canvas, Size size) {
    final foot = ink.text('0').height + 6, bottom = size.height - foot, top = ink.text('0').height / 2, slot = (size.width - left) / buckets.length;
    double y(double v) => bottom - (bottom - top) * v / ceiling;
    for (var v = 0.0; v <= ceiling + step / 2; v += step) {
      canvas.drawLine(Offset(left, y(v)), Offset(size.width, y(v)), Paint()..color = ink.grid..strokeWidth = 1);
      final p = ink.text(number(v.round())); p.paint(canvas, Offset(left - 8 - p.width, y(v) - p.height / 2));
    }
    final width = min(24.0, max(2.0, slot - 2));
    for (final (i, b) in buckets.indexed) {
      if (b.count == 0) continue;
      final x = left + slot * (i + 0.5), r = Radius.circular(min(4, width / 2));
      canvas.drawRRect(RRect.fromRectAndCorners(Rect.fromLTRB(x - width / 2, y(b.count.toDouble()), x + width / 2, bottom), topLeft: r, topRight: r),
        Paint()..color = picked == null || picked == i ? ink.potential : ink.potential.withValues(alpha: 0.45));
    }
    // As many names as fit, always with the last.
    String name(Bucket b) => switch (b.unit) { Unit.day => DateFormat.MMMd(_locale()).format(b.start), Unit.month => DateFormat.MMM(_locale()).format(b.start), Unit.year => '${b.start.year}' };
    final widest = buckets.map((b) => ink.text(name(b)).width).reduce(max) + 8, every = max(1, (widest / slot).ceil());
    for (var i = buckets.length - 1; i >= 0; i -= every) {
      final p = ink.text(name(buckets[i])), x = (left + slot * (i + 0.5) - p.width / 2).clamp(0.0, size.width - p.width);
      if (x >= left - 8) p.paint(canvas, Offset(x, bottom + 6));
    }
  }

  @override
  bool shouldRepaint(_AddedPainter old) => true;
}
