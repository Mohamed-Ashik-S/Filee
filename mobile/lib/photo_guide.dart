// How to photograph a form: a small drawing of the right framing, with short tips.
// Fillyyy also reads the tips aloud before the camera opens.
import 'package:flutter/material.dart';

const photoTips = {
  'en': [
    'Lay the blank form flat on a table',
    'Use good light, with no shadow on the paper',
    'Show all four corners inside the frame',
    'Hold the phone straight above and keep still',
  ],
  'hi': [
    'खाली फ़ॉर्म को मेज़ पर सीधा रखिए',
    'अच्छी रोशनी रखिए, काग़ज़ पर परछाईं न पड़े',
    'चारों कोने फ़्रेम के अंदर दिखें',
    'फ़ोन को ठीक ऊपर से पकड़िए और हिलाइए नहीं',
  ],
};

class PhotoGuide extends StatelessWidget {
  final String lang;
  const PhotoGuide(this.lang, {super.key});

  @override
  Widget build(BuildContext context) {
    final tips = photoTips[lang] ?? photoTips['en']!;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(width: 108, height: 140, child: CustomPaint(painter: _FramePainter())),
      const SizedBox(width: 12),
      Expanded(
        child: Column(children: [
          for (var i = 0; i < tips.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                CircleAvatar(radius: 10, backgroundColor: const Color(0xFFE0E4FF), child: Text('${i + 1}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF4338CA)))),
                const SizedBox(width: 8),
                Expanded(child: Text(tips[i], style: const TextStyle(fontSize: 14, height: 1.3))),
              ]),
            ),
        ]),
      ),
    ]);
  }
}

// A sheet of paper sitting inside four green corner brackets
class _FramePainter extends CustomPainter {
  const _FramePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12)), Paint()..color = const Color(0xFF1F2440));
    final paper = Rect.fromLTWH(w * 0.14, h * 0.11, w * 0.72, h * 0.78);
    canvas.drawRect(paper, Paint()..color = Colors.white);
    final line = Paint()..color = const Color(0xFFC7CBE0)..strokeWidth = 2.5..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(paper.left + 10, paper.top + 12), Offset(paper.right - 22, paper.top + 12), Paint()..color = const Color(0xFF4F46E5)..strokeWidth = 4..strokeCap = StrokeCap.round);
    for (var i = 1; i <= 5; i++) {
      final y = paper.top + 14 + i * paper.height * 0.14;
      canvas.drawLine(Offset(paper.left + 10, y), Offset(paper.right - 10, y), line);
    }
    final corner = Paint()..color = const Color(0xFF34D399)..strokeWidth = 4..style = PaintingStyle.stroke..strokeCap = StrokeCap.round;
    const len = 16.0, gap = 5.0;
    final r = paper.inflate(gap);
    for (final (p, dx, dy) in [(r.topLeft, 1.0, 1.0), (r.topRight, -1.0, 1.0), (r.bottomLeft, 1.0, -1.0), (r.bottomRight, -1.0, -1.0)]) {
      canvas.drawPath(Path()..moveTo(p.dx + dx * len, p.dy)..lineTo(p.dx, p.dy)..lineTo(p.dx, p.dy + dy * len), corner);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
