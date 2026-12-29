import 'dart:math';

import 'domain.dart';
import 'items.dart';
import 'prices.dart';

/// What a coin is always worth, whatever collectors pay.

/// Every price kept for each piece, the oldest first.
typedef PriceLog = Map<String, List<(DateTime, Map<String, double>)>>;

/// Potential value: Numista's for its condition, and never less than the [face] value it can be spent for.
/// Without a price or a condition to go by, that.
double potentialOf(Map<String, double>? byGrade, String grade, double face) => max(face, byGrade == null ? face : Price.worthOf(byGrade, grade) ?? face);
double facialOf(Iterable<Item> items) => items.fold(0, (a, i) => a + faceOf(i.piece));

/// Why a coin counts only as its face value.
enum Gap { price, grade, unpriced }

/// Empty when its potential value is known. [Gap.unpriced]: it has both, but Numista gives no figure for that condition, as for a proof.
Set<Gap> gapsOf(Item i, Price? price) => {
  if (price == null) Gap.price,
  if (i.grade.isEmpty) Gap.grade,
  if (price != null && i.grade.isNotEmpty && price.worth(i.grade) == null) Gap.unpriced,
};

/// Coins from before the app noted the date have a small number in its place.
bool isDated(Item i) => i.added > 1000000000000;
DateTime addedOn(Item i) => DateTime.fromMillisecondsSinceEpoch(i.added);
DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

/// The collection at the end of a day.
class ValuePoint {
  const ValuePoint(this.day, this.coins, this.potential, this.facial);
  final DateTime day;
  final int coins;
  final double potential, facial;
}

/// How the value of today's coins has grown: a point for each day something changed, and today.
/// Before the first price of a coin was asked for, that first price stands in for it.
List<ValuePoint> valueHistory(Iterable<Item> items, PriceLog log, DateTime now) {
  if (items.isEmpty) return const [];
  final today = dayOf(now), dated = items.where(isDated), pieces = {for (final i in items) i.piece};
  final days = {
    for (final i in dated) dayOf(addedOn(i)),
    for (final p in pieces) for (final e in log[p] ?? const <(DateTime, Map<String, double>)>[]) dayOf(e.$1),
    today,
  }.where((d) => !d.isAfter(today)).toList()..sort();
  // It starts the day before, with nothing or with the coins that have no date, so the first ones are seen to arrive.
  days.insert(0, DateTime(days.first.year, days.first.month, days.first.day - 1));
  return [for (final d in days) _at(d, items, log)];
}

ValuePoint _at(DateTime day, Iterable<Item> items, PriceLog log) {
  final end = DateTime(day.year, day.month, day.day + 1);
  var coins = 0, total = 0.0, facial = 0.0;
  for (final i in items) {
    if (isDated(i) && !addedOn(i).isBefore(end)) continue;
    final l = log[i.piece] ?? const <(DateTime, Map<String, double>)>[];
    final known = l.where((e) => e.$1.isBefore(end)).lastOrNull ?? l.firstOrNull;
    final own = faceOf(i.piece);
    coins++; facial += own; total += potentialOf(known?.$2, i.grade, own);
  }
  return ValuePoint(day, coins, total, facial);
}

/// Eraria's ranges, but for its single day: there is one value a day here. [code] is their name in the full-screen chart.
enum Span {
  week(7, '7D'), month(30, '1M'), quarter(91, '3M'), half(182, '6M'), year(365, '1A'), five(1826, '5A'), all(null, 'MAX');
  const Span(this.days, this.code);
  final int? days;
  final String code;
}

DateTime? startOf(Span s, DateTime now) => s.days == null ? null : DateTime(now.year, now.month, now.day - s.days! + 1);

/// Those inside the history, and the shortest that reaches past it, which shows it whole. The week, always.
Set<Span> spansFor(DateTime first, DateTime now) {
  final result = <Span>{Span.week};
  for (final s in Span.values) {
    result.add(s);
    if (s.days == null || startOf(s, now)!.isBefore(first)) break;
  }
  return result;
}

/// The part of the history from [start] on, beginning with how things stood then.
List<ValuePoint> since(List<ValuePoint> l, DateTime? start) {
  if (start == null || l.isEmpty) return l;
  final before = l.where((p) => !p.day.isAfter(start)).lastOrNull;
  return [if (before != null) ValuePoint(start, before.coins, before.potential, before.facial), ...l.where((p) => p.day.isAfter(start))];
}

enum Unit { day, month, year }

/// How many coins were added in a day, a month or a year.
class Bucket {
  Bucket(this.start, this.unit, this.count);
  final DateTime start;
  final Unit unit;
  final int count;
}

List<Bucket> additions(Iterable<Item> items, Span span, DateTime now) {
  final dates = [for (final i in items) if (isDated(i)) dayOf(addedOn(i))]..sort();
  if (dates.isEmpty) return const [];
  final first = dates.first, months = (now.year - first.year) * 12 + now.month - first.month + 1;
  final unit = switch (span) { Span.week || Span.month => Unit.day, Span.quarter || Span.half || Span.year => Unit.month, _ => months > 24 ? Unit.year : Unit.month };
  DateTime trim(DateTime d) => switch (unit) { Unit.day => d, Unit.month => DateTime(d.year, d.month), Unit.year => DateTime(d.year) };
  DateTime next(DateTime d) => switch (unit) { Unit.day => DateTime(d.year, d.month, d.day + 1), Unit.month => DateTime(d.year, d.month + 1), Unit.year => DateTime(d.year + 1) };
  var from = switch (span) {
    Span.week || Span.month => startOf(span, now)!,
    Span.quarter => DateTime(now.year, now.month - 2), Span.half => DateTime(now.year, now.month - 5), Span.year => DateTime(now.year, now.month - 11),
    // At least half a year of months, so a new collection is not one lone bar.
    _ => unit == Unit.year ? first : months < 6 ? DateTime(now.year, now.month - 5) : first,
  };
  final count = <DateTime, int>{};
  for (final d in dates) { count.update(trim(d), (n) => n + 1, ifAbsent: () => 1); }
  return [for (from = trim(from); !from.isAfter(now); from = next(from)) Bucket(from, unit, count[from] ?? 0)];
}

/// A round step that splits 0..[top] in at most [parts].
double niceStep(double top, {int parts = 4, bool whole = false}) {
  if (top <= 0) return 1;
  final raw = top / parts, power = pow(10, (log(raw) / ln10).floor()).toDouble();
  final step = [1, 2, 2.5, 5, 10].map((m) => m * power).firstWhere((s) => s >= raw * 0.999999);
  return whole ? max(1, step.ceilToDouble()) : step;
}
