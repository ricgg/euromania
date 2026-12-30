import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Where the coin is in a photo, in its pixels.
class Circle {
  const Circle(this.x, this.y, this.r);
  final double x, y, r;
}

/// The size of a photo once upright, and the coin in it, null when none is clear.
typedef Found = ({int width, int height, Circle? coin});

/// How the photos come out: the side in pixels, the part of it the coin fills, and what is around, always the same.
const cropSide = 1000, cropFill = 0.97, cropGround = 0xF1;

img.Image? _read(String path) { final i = img.decodeImage(File(path).readAsBytesSync()); return i == null ? null : img.bakeOrientation(i); }

/// For another isolate: it takes a moment.
Found? findCoin(String path) {
  final i = _read(path);
  return i == null ? null : (width: i.width, height: i.height, coin: locate(i));
}

/// For another isolate. Writes the coin alone, on the same ground and with even light.
bool cropCoin((String from, String to, Circle coin) job) {
  final i = _read(job.$1);
  if (i == null) return false;
  File(job.$2).writeAsBytesSync(img.encodeJpg(cut(i, job.$3), quality: 90));
  return true;
}

/// Looks for the edge of the coin: the lines across every edge meet at the centre of a circle, and its rim is the furthest strong ring around it.
Circle? locate(img.Image photo) {
  final k = max(1.0, max(photo.width, photo.height) / 240), w = (photo.width / k).floor(), h = (photo.height / k).floor();
  if (min(w, h) < 40) return null;
  final small = img.gaussianBlur(img.copyResize(photo, width: w, height: h, interpolation: img.Interpolation.average), radius: 2);
  final light = Float64List(w * h), gx = Float64List(w * h), gy = Float64List(w * h), power = Float64List(w * h);
  // Each colour on its own, or a gold coin on wood of the same brightness would have no edge.
  for (final channel in [0, 1, 2]) {
    for (final p in small) { light[p.y * w + p.x] = p[channel].toDouble(); }
    for (var y = 1; y < h - 1; y++) {
      for (var x = 1; x < w - 1; x++) {
        final i = y * w + x;
        final a = light[i - w + 1] + 2 * light[i + 1] + light[i + w + 1] - light[i - w - 1] - 2 * light[i - 1] - light[i + w - 1];
        final b = light[i + w - 1] + 2 * light[i + w] + light[i + w + 1] - light[i - w - 1] - 2 * light[i - w] - light[i - w + 1];
        final m = sqrt(a * a + b * b);
        if (m > power[i]) { power[i] = m; gx[i] = a / m; gy[i] = b / m; }
      }
    }
  }
  final strong = ([...power]..sort())[(w * h * 0.8).floor()], floor = strong.clamp(12.0, 45.0), cap = floor * 3;
  final small0 = min(w, h) * 0.12, large = min(w, h) * 0.56, votes = Float64List(w * h);
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      final i = y * w + x;
      if (power[i] < floor) continue;
      final weight = min(power[i], cap) / cap;
      for (final side in const [1, -1]) {
        for (var r = small0; r <= large; r++) {
          final cx = (x + side * gx[i] * r).round(), cy = (y + side * gy[i] * r).round();
          if (cx < 0 || cy < 0 || cx >= w || cy >= h) break;
          votes[cy * w + cx] += weight;
        }
      }
    }
  }
  // The votes of a neighbourhood, for the edge is never exact.
  final peaks = <(double, int, int)>[];
  for (var y = 2; y < h - 2; y++) {
    for (var x = 2; x < w - 2; x++) {
      var s = 0.0;
      for (var dy = -2; dy <= 2; dy++) { for (var dx = -2; dx <= 2; dx++) { s += votes[(y + dy) * w + x + dx]; } }
      peaks.add((s, x, y));
    }
  }
  peaks.sort((a, b) => b.$1.compareTo(a.$1));
  final centres = <(int, int)>[];
  for (final (_, x, y) in peaks) {
    if (centres.every((c) => (c.$1 - x).abs() + (c.$2 - y).abs() > 8)) centres.add((x, y));
    if (centres.length == 6) break;
  }

  const turns = 96;
  final cosines = [for (var a = 0; a < turns; a++) cos(2 * pi * a / turns)], sines = [for (var a = 0; a < turns; a++) sin(2 * pi * a / turns)];
  // How much of the ring lies on an edge that faces the centre.
  double ring(double cx, double cy, double r) {
    var s = 0.0;
    for (var a = 0; a < turns; a++) {
      final x = (cx + r * cosines[a]).round(), y = (cy + r * sines[a]).round();
      if (x < 1 || y < 1 || x >= w - 1 || y >= h - 1) continue;
      final i = y * w + x, along = (gx[i] * cosines[a] + gy[i] * sines[a]).abs();
      if (along > 0.8) s += min(1.0, power[i] / floor);
    }
    return s / turns;
  }

  (double, double, double, double) polish(double cx, double cy, double r) {
    var best = (ring(cx, cy, r), cx, cy, r);
    for (final step in const [2.0, 1.0, 0.5]) {
      for (var again = true; again;) {
        again = false;
        final (_, x, y, q) = best;
        for (final (dx, dy, dr) in const [(1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)]) {
          final s = ring(x + dx * step, y + dy * step, q + dr * step);
          if (s > best.$1 + 1e-6) { best = (s, x + dx * step, y + dy * step, q + dr * step); again = true; }
        }
      }
    }
    return best;
  }

  final rings = <(double, double, double, double)>[];
  for (final (x, y) in centres) {
    final scores = [for (var r = small0; r <= large; r++) (ring(x + 0.0, y + 0.0, r), r)]..sort((a, b) => b.$1.compareTo(a.$1));
    for (final (_, r) in scores.take(8)) { rings.add(polish(x + 0.0, y + 0.0, r)); }
  }
  rings.sort((a, b) => b.$1.compareTo(a.$1));
  if (rings.isEmpty || rings.first.$1 < 0.5) return null;
  // A coin has rings inside, such as that of its two metals. The rim is the outermost that is nearly as clear.
  final (_, x, y, r) = rings.where((c) => c.$1 >= max(0.5, rings.first.$1 * 0.72)).reduce((a, b) => b.$4 > a.$4 ? b : a);
  final rough = Circle((x + 0.5) * photo.width / w, (y + 0.5) * photo.height / h, r * photo.width / w);
  return _refine(photo, rough) ?? rough;
}

/// The rim to within a pixel or so. A shadow beside it fades slowly and the rim does not, so on each ray from the centre the sharpest steps count, and the circle most of them agree on is the coin.
Circle? _refine(img.Image photo, Circle rough) {
  final k = max(1.0, rough.r / 220), w = (photo.width / k).round(), h = (photo.height / k).round();
  final p = img.gaussianBlur(k == 1 ? img.Image.from(photo) : img.copyResize(photo, width: w, height: h, interpolation: img.Interpolation.average), radius: 1);
  final cx = rough.x / k, cy = rough.y / k, r0 = rough.r / k;
  const rays = 180;
  final points = <(double, double, int)>[];
  for (var a = 0; a < rays; a++) {
    final c = cos(2 * pi * a / rays), s = sin(2 * pi * a / rays), steps = <(double, double)>[];
    List<double>? before, last;
    for (var r = r0 * 0.8; r <= r0 * 1.22; r++) {
      final x = cx + r * c, y = cy + r * s;
      if (x < 0 || y < 0 || x > w - 1 || y > h - 1) break;
      final q = p.getPixelInterpolate(x, y, interpolation: img.Interpolation.linear), now = [q.r + 0.0, q.g + 0.0, q.b + 0.0];
      if (before != null) steps.add(([for (var i = 0; i < 3; i++) (now[i] - before[i]).abs()].reduce(max), r - 1));
      before = last; last = now;
    }
    steps.sort((x, y) => y.$1.compareTo(x.$1));
    final taken = <double>[];
    for (final (power, r) in steps) {
      if (power < 8 || taken.length == 4) break;
      if (taken.any((t) => (t - r).abs() < 4)) continue;
      taken.add(r); points.add((cx + r * c, cy + r * s, a));
    }
  }
  if (points.length < 40) return null;
  final near = max(1.5, r0 * 0.009), random = Random(1);
  double off((double, double, int) q, Circle c) => (sqrt(pow(q.$1 - c.x, 2) + pow(q.$2 - c.y, 2)) - c.r).abs();
  // Rays, not points: two steps on one ray are not twice the proof.
  int agree(Circle c, double within) => {for (final q in points) if (off(q, c) < within) q.$3}.length;
  final found = <(int, Circle)>[];
  for (var n = 0; n < 700; n++) {
    (double, double, int) any() => points[random.nextInt(points.length)];
    final (ax, ay, _) = any(); final (bx, by, _) = any(); final (dx, dy, _) = any();
    final d = 2 * (ax * (by - dy) + bx * (dy - ay) + dx * (ay - by));
    if (d.abs() < r0 * r0 * 0.2) continue;
    final a2 = ax * ax + ay * ay, b2 = bx * bx + by * by, d2 = dx * dx + dy * dy;
    final x = (a2 * (by - dy) + b2 * (dy - ay) + d2 * (ay - by)) / d, y = (a2 * (dx - bx) + b2 * (ax - dx) + d2 * (bx - ax)) / d, r = sqrt(pow(ax - x, 2) + pow(ay - y, 2));
    if ((r / r0 - 1).abs() > 0.2 || sqrt(pow(x - cx, 2) + pow(y - cy, 2)) > r0 * 0.15) continue;
    final c = Circle(x, y, r), votes = agree(c, near);
    if (votes > rays * 0.35) found.add((votes, c));
  }
  if (found.isEmpty) return null;
  // Many coins have a raised line just inside the rim, at times clearer than the rim itself.
  final most = found.map((f) => f.$1).reduce(max), outer = found.where((f) => f.$1 >= most * 0.6).map((f) => f.$2.r).reduce(max);
  final best = found.where((f) => f.$2.r > outer * 0.985).reduce((a, b) => b.$1 > a.$1 ? b : a);
  // The mean of those that agree.
  var c = best.$2;
  for (var n = 0; n < 4; n++) {
    final l = [for (final q in points) if (off(q, c) < near) q];
    var mx = 0.0, my = 0.0, mr = 0.0;
    for (final q in l) { final d = sqrt(pow(q.$1 - c.x, 2) + pow(q.$2 - c.y, 2)), e = d - c.r; mx += e * (q.$1 - c.x) / d; my += e * (q.$2 - c.y) / d; mr += e; }
    c = Circle(c.x + 2 * mx / l.length, c.y + 2 * my / l.length, c.r + mr / l.length);
  }
  return Circle((c.x + 0.5) * k, (c.y + 0.5) * k, c.r * k);
}

/// The coin alone. Its light is evened and set to the same level; its colour is left, for gold is not to turn into silver.
img.Image cut(img.Image photo, Circle c) {
  const side = cropSide, rim = side * cropFill / 2, mid = (side - 1) / 2;
  final out = img.Image(width: side, height: side), scale = c.r / rim;
  final light = Float64List(side * side), inside = Uint8List(side * side), rgb = Float64List(side * side * 3);
  // Read between pixels, or as the mean of a few when the photo is larger.
  final n = scale > 1.5 ? 2 : 1;
  for (var y = 0; y < side; y++) {
    for (var x = 0; x < side; x++) {
      final i = y * side + x, dx = x - mid, dy = y - mid;
      if (dx * dx + dy * dy > (rim + 1) * (rim + 1)) continue;
      var r = 0.0, g = 0.0, b = 0.0;
      for (var sy = 0; sy < n; sy++) {
        for (var sx = 0; sx < n; sx++) {
          final p = photo.getPixelInterpolate((c.x + (dx + (sx + 0.5) / n - 0.5) * scale).clamp(0, photo.width - 1), (c.y + (dy + (sy + 0.5) / n - 0.5) * scale).clamp(0, photo.height - 1), interpolation: img.Interpolation.linear);
          r += p.r; g += p.g; b += p.b;
        }
      }
      final d = n * n * photo.maxChannelValue;
      rgb[i * 3] = r / d; rgb[i * 3 + 1] = g / d; rgb[i * 3 + 2] = b / d;
      light[i] = 0.299 * rgb[i * 3] + 0.587 * rgb[i * 3 + 1] + 0.114 * rgb[i * 3 + 2]; inside[i] = 1;
    }
  }

  // The light that falls on it: a plane fitted to its brightness, so a shadow from one side goes and the relief stays.
  var s = 0.0, sx = 0.0, sy = 0.0, sxx = 0.0, count = 0;
  for (var y = 0; y < side; y += 3) {
    for (var x = 0; x < side; x += 3) {
      final i = y * side + x;
      if (inside[i] == 0) continue;
      final dx = (x - mid) / rim, dy = (y - mid) / rim;
      s += light[i]; sx += light[i] * dx; sy += light[i] * dy; sxx += dx * dx; count++;
    }
  }
  final mean = s / count, slopeX = sx / sxx, slopeY = sy / sxx;
  for (var y = 0; y < side; y++) {
    for (var x = 0; x < side; x++) {
      final i = y * side + x;
      if (inside[i] == 1) light[i] *= mean / max(mean * 0.4, mean + slopeX * (x - mid) / rim + slopeY * (y - mid) / rim);
    }
  }
  final all = <double>[for (var i = 0; i < light.length; i += 7) if (inside[i] == 1) light[i]]..sort();
  double at(double q) => all[((all.length - 1) * q).round()];
  // Darkest and brightest go to the same place in every photo, but never by so much that only noise is left.
  final low = at(0.01), high = max(at(0.99), low + 0.12), half = ((at(0.5) - low) / (high - low)).clamp(0.05, 0.95), gamma = (log(0.5) / log(half)).clamp(0.6, 1.6);
  for (var y = 0; y < side; y++) {
    for (var x = 0; x < side; x++) {
      final i = y * side + x;
      var r = cropGround + 0.0, g = r, b = r;
      if (inside[i] == 1) {
        final was = 0.299 * rgb[i * 3] + 0.587 * rgb[i * 3 + 1] + 0.114 * rgb[i * 3 + 2];
        final now = 0.06 + 0.88 * pow(((light[i] - low) / (high - low)).clamp(0.0, 1.0), gamma), gain = now / max(was, 0.02);
        final dx = x - mid, dy = y - mid, cover = (rim + 0.5 - sqrt(dx * dx + dy * dy)).clamp(0.0, 1.0);
        double mix(double v) => cropGround * (1 - cover) + min(255.0, v * gain * 255) * cover;
        r = mix(rgb[i * 3]); g = mix(rgb[i * 3 + 1]); b = mix(rgb[i * 3 + 2]);
      }
      out.setPixelRgb(x, y, r.round(), g.round(), b.round());
    }
  }
  return out;
}
