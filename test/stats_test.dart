import 'dart:io';

import 'package:euromania/domain.dart';
import 'package:euromania/europe_map.dart';
import 'package:euromania/full_chart_page.dart';
import 'package:euromania/items.dart';
import 'package:euromania/stats.dart';
import 'package:flutter_test/flutter_test.dart';

Item item(String id, DateTime at, {String piece = 'a', String grade = 'UNC'}) => Item(id, piece, at.millisecondsSinceEpoch, grade: grade);

void main() {
  final now = DateTime(2027, 3, 20, 18);
  final items = [item('1', DateTime(2027, 1, 5, 23, 59)), item('2', DateTime(2027, 3, 1), piece: 'b'), item('3', DateTime(2027, 3, 20, 9), piece: 'c')];
  final PriceLog log = {'a': [(DateTime(2027, 2, 1), {'unc': 10}), (DateTime(2027, 3, 10), {'unc': 30})], 'b': [(DateTime(2027, 3, 1), {'unc': 1.5})]};

  test('the value follows the coins and the prices of each day', () {
    expect([for (final p in valueHistory(items, log, now)) (p.day.month, p.day.day, p.coins, p.facial, p.potential)], [
      (1, 4, 0, 0.0, 0.0),   // Nothing yet.
      (1, 5, 1, 2.0, 10.0),  // Its first price stands in for the days before it.
      (2, 1, 1, 2.0, 10.0),
      (3, 1, 2, 4.0, 12.0),  // Below 2 euros it is still worth 2.
      (3, 10, 2, 4.0, 32.0),
      (3, 20, 3, 6.0, 34.0), // No price: 2 euros.
    ]);
  });

  test('without a condition, or for a proof, a coin counts as 2 euros', () {
    expect(potentialOf({'unc': 30}, '', 2), 2); expect(potentialOf({'unc': 30}, 'PP', 2), 2); expect(potentialOf(null, 'UNC', 0.5), 0.5); expect(potentialOf({'xf': 5}, 'C', 2), 5);
  });

  test('coins from before the dates are there from the start', () {
    final l = valueHistory([const Item('0', 'a', 0), ...items], const {}, now);
    expect([for (final p in l.take(2)) (p.day, p.coins)], [(DateTime(2027, 1, 4), 1), (DateTime(2027, 1, 5), 2)]); expect(l.last.coins, 4);
    expect(valueHistory([const Item('0', 'a', 0)], const {}, now).map((p) => p.coins), [1, 1]); expect(valueHistory([], const {}, now), isEmpty);
  });

  test('a span begins with how things stood', () {
    final l = since(valueHistory(items, log, now), startOf(Span.month, now));
    expect((l.first.day, l.first.coins, l.first.potential), (DateTime(2027, 2, 19), 1, 10.0)); expect(l.length, 4);
  });

  test('additions are counted by day, month or year without losing any', () {
    int total(List<Bucket> l) => l.fold(0, (n, b) => n + b.count);
    final d = additions(items, Span.month, now), m = additions(items, Span.year, now), a = additions(items, Span.all, now);
    expect((d.length, total(d)), (30, 2)); expect((m.length, total(m), m.last.count), (12, 3, 2)); expect((a.length, total(a)), (6, 3));
    expect([for (final s in [Span.week, Span.quarter, Span.half, Span.five]) additions(items, s, now).length], [7, 3, 6, 6]);
    final long = additions([item('0', DateTime(2020, 7)), ...items], Span.all, now);
    expect((long.first.unit, long.length, total(long)), (Unit.year, 8, 4));
  });

  test('only the ranges with history are offered, and one that shows it whole', () {
    expect(spansFor(DateTime(2027, 3, 20), now), {Span.week});
    expect(spansFor(DateTime(2027, 1, 4), now), {Span.week, Span.month, Span.quarter});
    expect(spansFor(DateTime(2015), now), Span.values.toSet());
  });

  test('the full-screen chart gets a value a day at UTC midnight', () {
    final input = chartInput(valueHistory(items, log, now), Span.month, title: 'x', drawings: '[]', dark: true), points = input['points']! as List;
    expect(points.first, {'time': DateTime.utc(2027, 1, 4).millisecondsSinceEpoch ~/ 1000, 'value': 0.0, 'face': 0.0});
    expect(points.every((p) => p['time'] % 86400 == 0), isTrue); expect((input['range'], input['theme']), ('1M', 'dark'));
  });

  test('the map has every country, and its classes leave no count out', () {
    final e = Europe.parse(File('assets/europe.json').readAsStringSync());
    expect({...e.shapes.keys, ...e.dots.keys}.containsAll(countryCodes), isTrue); expect(countryCodes.length, 25);
    expect(classesOf(0), isEmpty); expect(classesOf(1), [(1, 1)]); expect(classesOf(3), [(1, 1), (2, 2), (3, 3)]); expect(classesOf(40), [(1, 3), (4, 5), (6, 10), (11, 20), (21, 40)]);
    for (var n = 1; n < 300; n++) { final c = classesOf(n); expect(c.last.$2, n); expect(c.every((x) => x.$1 <= x.$2), isTrue, reason: '$n'); }
  });

  test('axis steps are round', () {
    expect([for (final v in <double>[3, 6, 34, 100, 101, 2217]) niceStep(v)], [1, 2, 10, 25, 50, 1000]);
    expect([for (final v in <double>[1, 5, 9]) niceStep(v, whole: true)], [1, 2, 3]);
  });
}
