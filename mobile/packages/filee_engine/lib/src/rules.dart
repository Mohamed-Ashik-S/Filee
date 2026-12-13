/// The ruled lines of a scanned form, found in its pixels: blank lines to write on, table borders, digit cells.
/// Text recognition only says where the print is; these say where the writing goes.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'skill.dart';

/// One straight ruled line in page fractions. Horizontal: [at] is its y, [from]..[to] its x. Vertical: the other way.
class Rule {
  final double at, from, to;
  const Rule(this.at, this.from, this.to);
  double get length => to - from;
  @override
  String toString() => '(${at.toStringAsFixed(3)}: ${from.toStringAsFixed(3)}-${to.toStringAsFixed(3)})';
}

class PageRules {
  final List<Rule> horizontal, vertical;
  final List<FormBox> ticks; // small empty squares to tick
  const PageRules([this.horizontal = const [], this.vertical = const [], this.ticks = const []]);
}

/// [gray] is the picture, one byte a pixel, row by row. [minH] and [minV] are the shortest lines that count, in
/// pixels: longer than any stroke of a printed letter.
PageRules findRules(Uint8List gray, int width, int height, {int? minH, int? minV}) {
  assert(gray.length >= width * height);
  // Darker than most of the paper: scans are near white with near black print.
  var sum = 0, n = 0;
  for (var i = 0; i < width * height; i += 37) {
    sum += gray[i];
    n++;
  }
  final limit = (sum / n * 0.72).round();

  List<Rule> scan(int across, int along, int Function(int a, int b) index, int shortest) {
    final open = <_Run>[];
    final done = <_Run>[];
    for (var a = 0; a < across; a++) {
      var start = -1, last = -1;
      void close() {
        if (start >= 0 && last - start + 1 >= shortest) {
          // the same line, seen on the row before (a line is a few pixels thick, and may lean a little)
          final same = open.where((r) => a - r.last <= 2 && start <= r.to + 3 && last >= r.from - 3).firstOrNull;
          if (same == null) {
            open.add(_Run(a, start, last));
          } else {
            same.last = a;
            if (start < same.from) same.from = start;
            if (last > same.to) same.to = last;
          }
        }
        start = -1;
      }

      for (var b = 0; b < along; b++) {
        if (gray[index(a, b)] < limit) {
          if (start < 0) start = b;
          last = b;
        } else if (start >= 0 && b - last > 2) {
          close();
        }
      }
      close();
      open.removeWhere((r) {
        if (a - r.last <= 2) return false;
        done.add(r);
        return true;
      });
    }
    done.addAll(open);
    // A line that leans a little can start as two pieces on different rows: join pieces that touch.
    done.sort((x, y) => x.first.compareTo(y.first));
    final joined = <_Run>[];
    for (final r in done) {
      final same = joined.where((j) => r.first - j.last <= 3 && r.from <= j.to + 3 && r.to >= j.from - 3).firstOrNull;
      if (same == null) {
        joined.add(r);
      } else {
        if (r.last > same.last) same.last = r.last;
        if (r.from < same.from) same.from = r.from;
        if (r.to > same.to) same.to = r.to;
      }
    }
    // Thick dark areas (logos, photo boxes, the table edge behind the page) are not ruled lines.
    final thick = across * 0.012 + 8;
    return [
      for (final r in joined)
        if (r.last - r.first + 1 <= thick && r.first > across * 0.005 && r.last < across * 0.995)
          Rule((r.first + r.last + 1) / 2 / across, r.from / along, (r.to + 1) / along)
    ]..sort((x, y) => x.at.compareTo(y.at));
  }

  return PageRules(
    scan(height, width, (y, x) => y * width + x, minH ?? (width * 0.035).round()),
    // the sides of small digit boxes are short: on a wide slip, measure by the height
    scan(width, height, (x, y) => y * width + x, minV ?? math.min(width * 0.022, height * 0.04).round()),
    _tickBoxes(gray, width, height, limit),
  );
}

/// Small hollow squares: a connected shape as wide as it is tall, dark along all four sides and empty inside. Found
/// from the shape itself, so a box that leans is still found (its thin sides break the straight-line search).
List<FormBox> _tickBoxes(Uint8List gray, int width, int height, int limit) {
  final least = (width * 0.018).round(), most = (width * 0.075).round();
  final seen = Uint8List(width * height);
  final stack = <int>[];
  final out = <FormBox>[];
  for (var start = 0; start < width * height; start++) {
    if (seen[start] != 0 || gray[start] >= limit) continue;
    var x1 = width, x2 = 0, y1 = height, y2 = 0;
    final shape = <int>[];
    seen[start] = 1;
    stack.add(start);
    while (stack.isNotEmpty) {
      final p = stack.removeLast();
      final x = p % width, y = p ~/ width;
      if (x < x1) x1 = x;
      if (x > x2) x2 = x;
      if (y < y1) y1 = y;
      if (y > y2) y2 = y;
      if (shape.length <= most * most) shape.add(p);
      for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -1; dx <= 1; dx++) {
          final nx = x + dx, ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= width || ny >= height) continue;
          final q = ny * width + nx;
          if (seen[q] == 0 && gray[q] < limit) {
            seen[q] = 1;
            stack.add(q);
          }
        }
      }
    }
    final w = x2 - x1 + 1, h = y2 - y1 + 1;
    final cut = x2 >= width - 2; // by the edge of the page: the right side may be missing
    if (h < least || h > most || w > most || w < (cut ? least * 0.6 : least) || (!cut && (w < h * 0.7 || w > h * 1.45))) continue;
    if (shape.length > w * h * 0.45) continue;
    final ix = (w * 0.24).round(), iy = (h * 0.24).round();
    var inside = 0;
    for (var y = y1 + iy; y <= y2 - iy; y++) {
      for (var x = x1 + ix; x <= x2 - ix; x++) {
        if (gray[y * width + x] < limit) inside++;
      }
    }
    if (inside > (w - 2 * ix) * (h - 2 * iy) * 0.03) continue;
    // how much of each side has ink in the outer band (a round letter fails this, a square does not)
    final top = <int>{}, bottom = <int>{}, left = <int>{}, right = <int>{};
    for (final p in shape) {
      final x = p % width - x1, y = p ~/ width - y1;
      if (y < h * 0.18) top.add(x);
      if (y >= h * 0.82) bottom.add(x);
      if (x < w * 0.18) left.add(y);
      if (x >= w * 0.82) right.add(y);
    }
    if (top.length < w * 0.79 || bottom.length < w * 0.79 || left.length < h * 0.79 || (!cut && right.length < h * 0.79)) continue;
    out.add(FormBox(x1 / width, y1 / height, w / width, h / height));
  }
  return out;
}

class _Run {
  final int first;
  int last, from, to;
  _Run(this.first, this.from, this.to) : last = first;
}
