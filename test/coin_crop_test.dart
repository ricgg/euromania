import 'dart:math';

import 'package:euromania/coin_crop.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// A coin of two metals with a line inside its rim, on a grainy table, darker towards one side.
img.Image photo({double x = 420, double y = 560, double r = 260, double light = 1, bool coin = true}) {
  final random = Random(3), i = img.Image(width: 900, height: 1200);
  for (final p in i) {
    final d = sqrt(pow(p.x - x, 2) + pow(p.y - y, 2)), grain = random.nextInt(24), k = light * (0.7 + 0.3 * p.x / 900);
    final (a, b, c) = !coin || d > r ? (120, 80, 50) : (d - r * 0.93).abs() < 3 ? (70, 70, 75) : d > r * 0.7 ? (190, 192, 198) : (sin(p.x / 9) * sin(p.y / 11) > 0.3 ? (150, 120, 60) : (205, 175, 95));
    p.setRgb((a + grain) * k, (b + grain) * k, (c + grain) * k);
  }
  return i;
}

void main() {
  test('the coin is found by its rim, not by the lines inside it', () {
    for (final (x, y, r) in [(420.0, 560.0, 260.0), (250.0, 900.0, 180.0), (450.0, 600.0, 430.0)]) {
      final c = locate(photo(x: x, y: y, r: r))!;
      expect(c.x, closeTo(x, r * 0.02)); expect(c.y, closeTo(y, r * 0.02)); expect(c.r, closeTo(r, r * 0.02));
    }
  });

  test('without a coin none is made up', () => expect(locate(photo(coin: false)), isNull));

  test('the ground is always the same, and a dark photo comes out like a bright one', () {
    double mean(img.Image i, int x0, int x1) { var s = 0.0, n = 0; for (var y = 300; y < 700; y += 4) { for (var x = x0; x < x1; x += 4) { s += i.getPixel(x, y).luminance; n++; } } return s / n; }
    final [bright, dark] = [for (final l in [1.0, 0.4]) cut(photo(light: l), const Circle(420, 560, 260))];
    for (final i in [bright, dark]) {
      expect((i.width, i.height), (cropSide, cropSide));
      for (final (x, y) in [(0, 0), (999, 0), (0, 999), (999, 999), (60, 60)]) { final p = i.getPixel(x, y); expect((p.r, p.g, p.b), (cropGround, cropGround, cropGround)); }
      // The side that was in shadow is as light as the other.
      expect(mean(i, 60, 140), closeTo(mean(i, 860, 940), 12));
    }
    expect(mean(dark, 300, 700), closeTo(mean(bright, 300, 700), 12));
    // Gold is still gold.
    final p = bright.getPixel(500, 500); expect(p.r, greaterThan(p.b * 1.3));
  });
}
