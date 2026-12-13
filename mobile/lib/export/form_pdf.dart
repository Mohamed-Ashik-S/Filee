import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:filee_engine/filee_engine.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../ui_text.dart';
import '../widgets/form_preview.dart';
import 'pdf_writer.dart';

/// The filled form as a PDF, made on the phone: page 1 is the form picture with the answers written on it (the
/// same painter as the screen), then the numbered answer list, what to do by hand and what is still to find.
/// Pages are drawn by Flutter, so Hindi text is shaped correctly. Nothing leaves the phone unless the user shares it.
Future<File> exportFormPdf({
  required FormSkill form,
  required ui.Image? image,
  required Map<String, String> values,
  Map<String, String>? drawn, // the answers written on the picture (default: all)
  required List<SkillField> later,
  required Lang lang,
  DateTime? now,
}) async {
  now ??= DateTime.now();
  final pages = <PdfImagePage>[];
  if (image != null) pages.add(await _formPage(form, image, drawn ?? values));
  pages.addAll(await _listPages(form, values, later, lang, now));
  final bytes = buildImagePdf(pages, title: form.title.en);
  final dir = Directory('${(await getTemporaryDirectory()).path}/pdf')..createSync(recursive: true);
  for (final old in dir.listSync()) {
    try {
      old.deleteSync(); // only the latest export is kept on the phone
    } catch (_) {}
  }
  String two(int n) => n.toString().padLeft(2, '0');
  final stamp = '${now.year}${two(now.month)}${two(now.day)}-${two(now.hour)}${two(now.minute)}';
  return File('${dir.path}/filee-${form.id}-$stamp.pdf')..writeAsBytesSync(bytes);
}

const _maxSide = 2400; // pixels: sharp when printed on A4, and small enough for the phone's memory

Future<PdfImagePage> _formPage(FormSkill form, ui.Image image, Map<String, String> values) async {
  final scale = math.min(1.0, _maxSide / math.max(image.width, image.height));
  final w = (image.width * scale).round(), h = (image.height * scale).round();
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec);
  canvas.drawRect(Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint()..color = Colors.white);
  FormPainter(image, layoutAnswers(form, values), null).paint(canvas, Size(w.toDouble(), h.toDouble()));
  return _toPage(rec.endRecording(), w, h);
}

// A4 at 150 dots per inch.
const _pageW = 1240, _pageH = 1754, _margin = 100.0;

Future<List<PdfImagePage>> _listPages(FormSkill form, Map<String, String> values, List<SkillField> later, Lang lang, DateTime now) async {
  String say(String k) => UiText.get(k, lang);
  const ink = Color(0xFF111111);
  const grey = Color(0xFF555555);
  // Each line: text, size, bold, colour, space before.
  final lines = <(String, double, bool, Color, double)>[
    (form.title.get(lang), 44, true, ink, 0),
    (say('filledOn').replaceAll('{date}', '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year}'), 26, false, grey, 8),
    (say('answerList'), 32, true, ink, 40),
    for (var i = 0; i < form.fields.length; i++)
      if (values[form.fields[i].id] != null)
        ('${i + 1}. ${form.fields[i].label.get(lang)}:  ${localValue(form.fields[i], values[form.fields[i].id], lang)}', 28, false, ink, 14),
    if (form.handSteps.isNotEmpty) ...[
      (say('byHand'), 32, true, ink, 40),
      for (final h in form.handSteps) ('•  ${h.text.get(lang)}', 28, false, ink, 14),
    ],
    if (later.isNotEmpty) ...[
      (say('stillToFind'), 32, true, ink, 40),
      for (final f in later) ('•  ${f.label.get(lang)}${f.help != null ? ': ${f.help!.get(lang)}' : ''}', 28, false, ink, 14),
    ],
  ];
  final footer = TextPainter(
    text: TextSpan(text: say('pdfFooter'), style: const TextStyle(fontSize: 22, color: grey)),
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: _pageW - 2 * _margin);

  final pages = <PdfImagePage>[];
  ui.PictureRecorder? rec;
  late Canvas canvas;
  var y = 0.0;
  Future<void> finish() async {
    footer.paint(canvas, Offset(_margin, _pageH - _margin + 20 - footer.height));
    pages.add(await _toPage(rec!.endRecording(), _pageW, _pageH));
    rec = null;
  }

  for (final (text, size, bold, color, before) in lines) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontSize: size, fontWeight: bold ? FontWeight.bold : FontWeight.normal, color: color, height: 1.3)),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: _pageW - 2 * _margin);
    if (rec != null && y + before + tp.height > _pageH - _margin - footer.height - 20) await finish();
    if (rec == null) {
      rec = ui.PictureRecorder();
      canvas = Canvas(rec!);
      canvas.drawRect(const Rect.fromLTWH(0, 0, _pageW * 1.0, _pageH * 1.0), Paint()..color = Colors.white);
      y = _margin;
    } else {
      y += before;
    }
    tp.paint(canvas, Offset(_margin, y));
    y += tp.height;
  }
  await finish();
  return pages;
}

Future<PdfImagePage> _toPage(ui.Picture picture, int w, int h) async {
  final img = await picture.toImage(w, h);
  final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
  img.dispose();
  picture.dispose();
  return PdfImagePage(w, h, rgbaToRgb(data!.buffer.asUint8List()));
}
