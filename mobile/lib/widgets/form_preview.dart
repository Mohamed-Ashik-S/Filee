import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:filee_engine/filee_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../ui_text.dart';

const _ink = Color(0xFF0D2A8A); // blue pen
const _mark = Color(0x66FFD600); // highlight of the field being asked

/// The form picture with the answers written on it by our own code (never AI image generation).
/// [highlight] marks where the current question's answer will go. Tap to see it full screen.
class FormPreview extends StatelessWidget {
  final FormSkill form;
  final ui.Image? image;
  final Map<String, String> values;
  final Lang lang;
  final FormBox? highlight;

  const FormPreview({super.key, required this.form, required this.image, required this.values, required this.lang, this.highlight});

  @override
  Widget build(BuildContext context) {
    final img = image;
    if (img == null) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: Text(UiText.get('noPreview', lang), textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
      );
    }
    final picture = AspectRatio(
      aspectRatio: img.width / img.height,
      child: CustomPaint(painter: FormPainter(img, layoutAnswers(form, values), highlight)),
    );
    return GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(form.title.get(lang))),
          body: InteractiveViewer(maxScale: 5, child: Center(child: picture)),
        ),
      )),
      child: Semantics(label: form.title.get(lang), image: true, child: picture),
    );
  }
}

class FormPainter extends CustomPainter {
  final ui.Image image;
  final List<DrawOp> ops;
  final FormBox? highlight;
  FormPainter(this.image, this.ops, this.highlight);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    Rect rect(FormBox b) => Rect.fromLTWH(b.x * w, b.y * h, b.w * w, b.h * h);

    paintImage(canvas: canvas, rect: Offset.zero & size, image: image, fit: BoxFit.fill, filterQuality: FilterQuality.medium);
    final hl = highlight;
    if (hl != null) canvas.drawRect(rect(hl), Paint()..color = _mark);

    for (final op in ops) {
      switch (op) {
        case EraseOp(:final box):
          canvas.drawRect(rect(box), Paint()..color = Colors.white);
        case TickOp(:final box):
          final r = rect(box);
          final path = Path()
            ..moveTo(r.left + r.width * 0.2, r.center.dy)
            ..lineTo(r.left + r.width * 0.42, r.bottom - r.height * 0.2)
            ..lineTo(r.right - r.width * 0.15, r.top + r.height * 0.15);
          canvas.drawPath(
              path,
              Paint()
                ..color = _ink
                ..style = PaintingStyle.stroke
                ..strokeWidth = math.max(1.5, r.height * 0.15)
                ..strokeCap = StrokeCap.round);
        case CellsOp(:final text, :final box, :final count):
          final r = rect(box);
          final cell = r.width / count;
          final size = math.min(r.height * 0.75, cell * 1.1);
          final chars = text.split('');
          for (var i = 0; i < chars.length; i++) {
            final tp = _text(chars[i], size);
            tp.paint(canvas, Offset(r.left + cell * (i + 0.5) - tp.width / 2, r.center.dy - tp.height / 2));
          }
        case FittedOp(:final text, :final box):
          final r = rect(box);
          var tp = _text(text, r.height * 0.7);
          if (tp.width > r.width * 0.98) tp = _text(text, r.height * 0.7 * r.width * 0.98 / tp.width);
          tp.paint(canvas, Offset(r.left + 2, r.center.dy - tp.height / 2));
      }
    }
  }

  TextPainter _text(String s, double size) => TextPainter(
        text: TextSpan(text: s, style: TextStyle(color: _ink, fontSize: size, fontWeight: FontWeight.bold, height: 1)),
        textDirection: TextDirection.ltr,
      )..layout();

  @override
  bool shouldRepaint(FormPainter old) => old.image != image || old.ops != ops || old.highlight != highlight;
}
