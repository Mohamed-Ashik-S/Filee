// The Filly logo (assets/brand/filly-logo.svg), drawn in code so the splash can move its parts:
// a paper form that is also a speech bubble, two written lines and a soft voice wave.
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

const _tile = Color(0xFF2F7D70);
const _paper = Color(0xFFF6F3F0);
const _fold = Color(0xFFCFE3DD);
const _lines = Color(0xFF9CC7BC);
const _wave = Color(0xFFE3A98A);

class LogoPainter extends CustomPainter {
  /// 0..1 for each part: the tile, the bubble rising in, the lines writing, the wave
  final double tile, bubble, lines, wave;
  const LogoPainter({this.tile = 1, this.bubble = 1, this.lines = 1, this.wave = 1});

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 512;
    canvas.scale(k);
    // tile: settles from a little smaller
    canvas.save();
    final ts = 0.92 + 0.08 * tile;
    canvas.translate(256, 256);
    canvas.scale(ts);
    canvas.translate(-256, -256);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 512, 512), const Radius.circular(116)),
        Paint()..color = _tile.withValues(alpha: tile));
    canvas.restore();
    if (bubble <= 0) return;
    // bubble: rises 18 px and fades in
    canvas.save();
    canvas.translate(0, 18 * (1 - bubble));
    final a = bubble;
    final sheet = Path()
      ..moveTo(150, 118)
      ..lineTo(318, 118)
      ..lineTo(378, 178)
      ..lineTo(378, 336)
      ..arcToPoint(const Offset(350, 364), radius: const Radius.circular(28))
      ..lineTo(232, 364)
      ..lineTo(172, 414)
      ..lineTo(180, 364)
      ..lineTo(150, 364)
      ..arcToPoint(const Offset(122, 336), radius: const Radius.circular(28))
      ..lineTo(122, 146)
      ..arcToPoint(const Offset(150, 118), radius: const Radius.circular(28))
      ..close();
    canvas.drawPath(sheet, Paint()..color = _paper.withValues(alpha: a));
    final fold = Path()
      ..moveTo(318, 118)
      ..lineTo(318, 158)
      ..arcToPoint(const Offset(338, 178), radius: const Radius.circular(20), clockwise: false)
      ..lineTo(378, 178)
      ..close();
    canvas.drawPath(fold, Paint()..color = _fold.withValues(alpha: a));
    // lines: written from left to right, one after the other
    void bar(double x, double y, double w, double h, Color c) {
      if (w <= 0) return;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, math.max(w, h), h), Radius.circular(h / 2)), Paint()..color = c);
    }
    final l1 = (lines * 2).clamp(0.0, 1.0), l2 = (lines * 2 - 1).clamp(0.0, 1.0);
    bar(164, 196, 128 * l1, 20, _lines.withValues(alpha: l1 > 0 ? a : 0));
    bar(164, 242, 96 * l2, 20, _lines.withValues(alpha: l2 > 0 ? a : 0));
    // wave: five bars that grow in turn, then breathe once
    const xs = <double>[164, 198, 232, 266, 300], hs = <double>[34, 54, 26, 46, 22];
    for (var i = 0; i < 5; i++) {
      final t = ((wave * 1.6) - i * 0.15).clamp(0.0, 1.0);
      if (t <= 0) continue;
      final pulse = 1 + 0.18 * math.sin(t * math.pi);
      final h = hs[i] * Curves.easeOutBack.transform(t) * pulse;
      // fixed width: only the height grows (bar() would widen a tall bar into a blob)
      if (h > 0) canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(xs[i], 309 - h / 2, 18, h), Radius.circular(math.min(9, h / 2))), Paint()..color = _wave.withValues(alpha: a));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant LogoPainter o) => o.tile != tile || o.bubble != bubble || o.lines != lines || o.wave != wave;
}

class FillyLogo extends StatelessWidget {
  final double size;
  const FillyLogo({super.key, this.size = 44});
  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: const CustomPaint(painter: LogoPainter()));
}
