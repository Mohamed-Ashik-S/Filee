// Draws the answers onto the form image (port of public/js/render.js): what you see is exactly
// what you said, written by our code (not AI image generation).
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'format.dart';
import 'models.dart';

const ink = Color(0xFF0B3D91);
const _cellCount = {'aadhaar': 12, 'phone': 10, 'pincode': 6};

class FormPainter extends CustomPainter {
  final ui.Image image;
  final FormDef form;
  final Map<String, String> answers;
  final String? highlightId;
  final List<Box> glow; // extra boxes to glow (for example the signature on the result)
  FormPainter(this.image, this.form, this.answers, {this.highlightId, this.glow = const []});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final scale = w / image.width;
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    paintImage(canvas: canvas, rect: Offset.zero & size, image: image, fit: BoxFit.fill, filterQuality: FilterQuality.medium);

    void glowBox(Box b) {
      final pad = 5 * scale;
      final r = RRect.fromRectAndRadius(Rect.fromLTWH(b.x * w - pad, b.y * h - pad, b.w * w + pad * 2, b.h * h + pad * 2), Radius.circular(6 * scale));
      canvas.drawRRect(r, Paint()..color = const Color(0x4DFBBF24)..maskFilter = MaskFilter.blur(BlurStyle.normal, 8 * scale));
      canvas.drawRRect(r, Paint()..color = const Color(0x4DFBBF24));
      canvas.drawRRect(r, Paint()..color = const Color(0xFFF59E0B)..style = PaintingStyle.stroke..strokeWidth = math.max(1.5, 2.5 * scale));
    }

    if (highlightId != null) {
      for (final f in form.fields) { if (f.id == highlightId && f.box != null) glowBox(fieldBounds(f)); }
    }
    for (final b in glow) glowBox(b);

    for (var i = 0; i < form.fields.length; i++) {
      final f = form.fields[i];
      final b = f.box;
      if (b == null) continue;
      final px = b.x * w, pw = b.w * w;
      var py = b.y * h, ph = b.h * h;
      final minH = h * 0.022;
      if (form.uploaded && ph < minH) { py -= minH - ph; ph = minH; }

      if (form.badges) {
        final r = math.max(9.0, math.min(ph * 0.32, 16 * scale));
        final bx = math.max(r + 2, px - r - 6);
        canvas.drawCircle(Offset(bx, py + ph / 2), r, Paint()..color = const Color(0xFFB3261E));
        _text(canvas, '${i + 1}', Offset(bx, py + ph / 2), r * 1.1, Colors.white, center: true);
      }

      final value = answers[f.id];
      if (value == null || value.isEmpty) continue;
      final tick = f.optionBoxes?[value];
      if (f.erase) {
        canvas.drawRect(Rect.fromLTWH(px - 1, py - 1, pw + 2, ph + 2), Paint()..color = Colors.white);
      } else if (form.uploaded && f.hint && tick == null) {
        final inset = math.max(2 * scale, math.min(ph, pw) * 0.12);
        canvas.drawRect(Rect.fromLTWH(px + inset, py + inset, pw - inset * 2, ph - inset * 2), Paint()..color = Colors.white);
      }
      if (tick != null) { _tick(canvas, tick.x * w, tick.y * h, tick.w * w, tick.h * h); continue; }

      final cells = f.cells ?? (form.sample ? (_cellCount[f.type] ?? 0) : 0);
      final chars = cells > 0 ? _cellChars(f, f.rows != null ? value.toUpperCase() : value) : '';
      if (f.rows != null && cells > 0) {
        final rows = _splitForCells(value.toUpperCase(), cells);
        if (rows.length <= f.rows!.length) {
          for (var r = 0; r < rows.length; r++) {
            final rb = f.rows![r];
            _cells(canvas, rows[r], rb.x * w, rb.y * h, rb.w * w, rb.h * h, cells);
          }
          continue;
        }
        final first = f.rows!.first, last = f.rows!.last;
        _fitted(canvas, value, first.x * w, first.y * h, first.w * w, (last.y + last.h - first.y) * h, scale);
        continue;
      }
      if (cells > 0 && chars.length <= cells) {
        _cells(canvas, chars, px, py, pw, ph, cells);
      } else if (cells > 0) {
        _cells(canvas, chars, px, py, pw, ph, chars.length);
      } else {
        _fitted(canvas, displayValue(f, value), px, py, pw, ph, scale);
      }
    }
  }

  void _text(Canvas c, String s, Offset at, double size, Color color, {bool center = false, FontWeight weight = FontWeight.w700}) {
    final tp = TextPainter(text: TextSpan(text: s, style: TextStyle(fontSize: size, color: color, fontWeight: weight, height: 1)), textDirection: TextDirection.ltr)..layout();
    tp.paint(c, center ? at - Offset(tp.width / 2, tp.height / 2) : at);
  }

  void _fitted(Canvas c, String text, double px, double py, double pw, double ph, double scale) {
    final pad = 8 * scale;
    var size = math.min(ph * 0.72, 40 * scale);
    late TextPainter tp;
    while (true) {
      tp = TextPainter(
        text: TextSpan(text: text, style: TextStyle(fontSize: size, color: ink, fontWeight: FontWeight.w600, height: 1.15)),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: math.max(1, pw - pad * 2));
      if (tp.height <= ph - pad * 0.5 || size <= 10 * scale) break;
      size *= 0.92;
    }
    tp.paint(c, Offset(px + pad, py + (ph - tp.height) / 2));
  }

  void _cells(Canvas c, String value, double px, double py, double pw, double ph, int n) {
    final cw = pw / n;
    final size = math.min(ph * 0.7, cw * 0.8);
    final chars = value.runes.map(String.fromCharCode).toList();
    for (var i = 0; i < chars.length && i < n; i++) {
      _text(c, chars[i], Offset(px + cw * i + cw / 2, py + ph / 2 + 1), size, ink, center: true);
    }
  }

  void _tick(Canvas c, double px, double py, double pw, double ph) {
    final s = math.max(pw, ph), cx = px + pw / 2, cy = py + ph / 2;
    final p = Path()
      ..moveTo(cx - s * 0.32, cy + s * 0.02)
      ..lineTo(cx - s * 0.08, cy + s * 0.3)
      ..lineTo(cx + s * 0.42, cy - s * 0.38);
    c.drawPath(p, Paint()..color = ink..style = PaintingStyle.stroke..strokeWidth = math.max(2.5, s * 0.16)..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(covariant FormPainter old) => true;
}

String _cellChars(FieldDef f, String v) => f.type == 'date' ? v.replaceAll('/', '') : v.replaceAll(RegExp(r'\s+'), '');

List<String> _splitForCells(String text, int n) {
  final rows = <String>[];
  var row = '';
  for (var word in text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty)) {
    while (word.length > n) {
      if (row.isNotEmpty) { rows.add(row); row = ''; }
      rows.add(word.substring(0, n));
      word = word.substring(n);
    }
    if (word.isEmpty) continue;
    if (row.isEmpty) row = word;
    else if (row.length + 1 + word.length <= n) row = '$row $word';
    else { rows.add(row); row = word; }
  }
  if (row.isNotEmpty) rows.add(row);
  return rows;
}

Box fieldBounds(FieldDef f) {
  final boxes = [if (f.box != null) f.box!, ...?f.rows, ...?f.optionBoxes?.values];
  final x0 = boxes.map((b) => b.x).reduce(math.min), y0 = boxes.map((b) => b.y).reduce(math.min);
  final x1 = boxes.map((b) => b.x + b.w).reduce(math.max), y1 = boxes.map((b) => b.y + b.h).reduce(math.max);
  return Box(x0, y0, x1 - x0, y1 - y0);
}

/// Full-size PNG of the filled form, for sharing or printing
Future<Uint8List> renderPng(ui.Image image, FormDef form, Map<String, String> answers) async {
  final width = math.max(image.width.toDouble(), 1600.0);
  final size = Size(width, width * image.height / image.width);
  final rec = ui.PictureRecorder();
  FormPainter(image, form, answers).paint(Canvas(rec), size);
  final out = await rec.endRecording().toImage(size.width.round(), size.height.round());
  final bytes = await out.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}
