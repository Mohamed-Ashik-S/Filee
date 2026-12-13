/// Straightening a photo of a form taken at a slant: the lean of its lines is measured in four places (top, bottom,
/// left, right), and the picture is warped so they run level and upright. The ruled-line finder and the placing
/// rules expect straight lines.
library;

import 'dart:math' as math;
import 'dart:typed_data';

/// Four corners in the picture (top-left, top-right, bottom-right, bottom-left, as x, y pairs) that should become the
/// corners of an upright rectangle [width] x [height].
class Straighten {
  final List<double> corners;
  final double width, height;
  const Straighten(this.corners, this.width, this.height);
}

const _maxLean = 14.0; // degrees; more than this is not a slightly tilted photo

/// The lean (slope) of the lines running along one direction, from the dark pixels of a region: the slope at which
/// they pile up in the fewest rows. Null when the region has too little print to say.
double? _slope(List<(int, int)> dark) {
  if (dark.length < 200) return null;
  double score(double slope) {
    final bins = <int, int>{};
    for (final (along, across) in dark) {
      final k = (across - along * slope).round() >> 1;
      bins[k] = (bins[k] ?? 0) + 1;
    }
    var s = 0.0;
    for (final n in bins.values) {
      s += n.toDouble() * n;
    }
    return s;
  }

  double search(double from, double to, double step) {
    var best = 0.0, bestScore = -1.0;
    for (var deg = from; deg <= to + 1e-9; deg += step) {
      final s = score(math.tan(deg * math.pi / 180));
      if (s > bestScore) {
        bestScore = s;
        best = deg;
      }
    }
    return best;
  }

  final rough = search(-_maxLean, _maxLean, 1);
  return math.tan(search(rough - 0.9, rough + 0.9, 0.15) * math.pi / 180);
}

/// The dark pixels of print and lines: darker than the paper around them.
List<(int, int)> _dark(Uint8List gray, int width, int height, int x1, int y1, int x2, int y2, int limit, {required bool horizontal}) {
  final out = <(int, int)>[];
  // runs along the direction looked for, so that letters and the other direction's lines count little
  final step = math.max(1, (math.max(width, height) / 1600).round());
  final minRun = math.max(6, (width * 0.012).round());
  final aEnd = horizontal ? y2 : x2, bStart = horizontal ? x1 : y1, bEnd = horizontal ? x2 : y2;
  final aStart = horizontal ? y1 : x1;
  // for a leaning line a run is short, so only a few pixels are asked for
  final need = math.max(3, minRun ~/ 6);
  for (var a = aStart; a < aEnd; a += 1) {
    var run = 0;
    for (var b = bStart; b <= bEnd; b++) {
      final isDark = b < bEnd && gray[horizontal ? a * width + b : b * width + a] < limit;
      if (isDark) {
        run++;
        continue;
      }
      if (run >= need) {
        for (var k = b - run; k < b; k += step) {
          out.add((k, a));
        }
      }
      run = 0;
    }
  }
  return out;
}

/// How to straighten the picture, or null when its lines are straight already (or it cannot be told).
Straighten? straighten(Uint8List gray, int width, int height) {
  var sum = 0, n = 0;
  for (var i = 0; i < width * height; i += 37) {
    sum += gray[i];
    n++;
  }
  final limit = (sum / n * 0.72).round();
  double? lean(double fx1, double fy1, double fx2, double fy2, bool horizontal) => _slope(_dark(gray, width, height,
      (fx1 * width).round(), (fy1 * height).round(), (fx2 * width).round(), (fy2 * height).round(), limit,
      horizontal: horizontal));

  // x-leaning of the level lines in the top and bottom halves, of the upright lines in the left and right halves
  final top = lean(0.02, 0.02, 0.98, 0.5, true), bottom = lean(0.02, 0.5, 0.98, 0.98, true);
  final left = lean(0.02, 0.02, 0.45, 0.98, false), right = lean(0.55, 0.02, 0.98, 0.98, false);
  final a = top ?? bottom ?? 0, b = bottom ?? top ?? 0, c = left ?? right ?? 0, d = right ?? left ?? 0;
  if ([a, b, c, d].every((s) => s.abs() < 0.006)) return null; // within a third of a degree

  // Four lines: y = y0 + s * (x - cx) for the level ones, x = x0 + s * (y - cy) for the upright ones, through the
  // middle of the region each lean was measured in.
  final cx = width / 2, cy = height / 2;
  final yt = height * 0.26, yb = height * 0.74, xl = width * 0.235, xr = width * 0.765;
  (double, double) meet(double y0, double sh, double x0, double sv) {
    // x = x0 + sv * (y - cy), y = y0 + sh * (x - cx)
    final x = (x0 + sv * (y0 - sh * cx - cy)) / (1 - sv * sh);
    return (x, y0 + sh * (x - cx));
  }

  final tl = meet(yt, a, xl, c), tr = meet(yt, a, xr, d), br = meet(yb, b, xr, d), bl = meet(yb, b, xl, c);
  double dist((double, double) p, (double, double) q) => math.sqrt(math.pow(p.$1 - q.$1, 2) + math.pow(p.$2 - q.$2, 2));
  return Straighten(
    [tl.$1, tl.$2, tr.$1, tr.$2, br.$1, br.$2, bl.$1, bl.$2],
    (dist(tl, tr) + dist(bl, br)) / 2,
    (dist(tl, bl) + dist(tr, br)) / 2,
  );
}
