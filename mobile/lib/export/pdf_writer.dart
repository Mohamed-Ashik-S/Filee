import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// One PDF page holding one picture, scaled to fit the page with a margin.
class PdfImagePage {
  final int width; // pixels
  final int height;
  final Uint8List rgb; // width * height * 3 bytes, top row first
  const PdfImagePage(this.width, this.height, this.rgb);
}

/// A small PDF writer: A4 pages (turned sideways for a wide picture), each with one picture (compressed with zlib, which the phone does natively).
/// Enough for Filee's export and needs no PDF library.
Uint8List buildImagePdf(List<PdfImagePage> pages, {String title = ''}) {
  const a4Short = 595.28, a4Long = 841.89, margin = 24.0; // A4 in points
  final out = BytesBuilder(copy: false);
  final offsets = <int>[];
  var length = 0;
  void raw(List<int> b) {
    out.add(b);
    length += b.length;
  }

  void text(String s) => raw(latin1.encode(s));
  void object(String body, [List<int>? stream]) {
    offsets.add(length);
    text('${offsets.length} 0 obj\n$body\n');
    if (stream != null) {
      text('stream\n');
      raw(stream);
      text('\nendstream\n');
    }
    text('endobj\n');
  }

  String num(double v) => v.toStringAsFixed(2);
  String pdfString(String s) =>
      '(${s.replaceAll(RegExp(r'[^\x20-\x7E]'), '').replaceAll(r'\', r'\\').replaceAll('(', r'\(').replaceAll(')', r'\)')})';

  raw([0x25, 0x50, 0x44, 0x46, 0x2D, 0x31, 0x2E, 0x34, 0x0A, 0x25, 0xE2, 0xE3, 0xCF, 0xD3, 0x0A]); // %PDF-1.4 + binary mark
  // Objects: 1 catalog, 2 page tree, 3 info, then per page: page, contents, image.
  final pageIds = [for (var i = 0; i < pages.length; i++) 4 + i * 3];
  object('<< /Type /Catalog /Pages 2 0 R >>');
  object('<< /Type /Pages /Kids [${pageIds.map((id) => '$id 0 R').join(' ')}] /Count ${pages.length} >>');
  object('<< /Title ${pdfString(title)} /Producer (Filee) >>');
  for (var i = 0; i < pages.length; i++) {
    final p = pages[i];
    final id = pageIds[i];
    final wide = p.width > p.height;
    final pageW = wide ? a4Long : a4Short, pageH = wide ? a4Short : a4Long;
    final scale = [(pageW - 2 * margin) / p.width, (pageH - 2 * margin) / p.height].reduce((a, b) => a < b ? a : b);
    final w = p.width * scale, h = p.height * scale;
    final x = (pageW - w) / 2, y = (pageH - h) / 2;
    object('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${num(pageW)} ${num(pageH)}] '
        '/Resources << /XObject << /Im0 ${id + 2} 0 R >> >> /Contents ${id + 1} 0 R >>');
    final content = latin1.encode('q ${num(w)} 0 0 ${num(h)} ${num(x)} ${num(y)} cm /Im0 Do Q');
    object('<< /Length ${content.length} >>', content);
    final data = ZLibCodec(level: 6).encode(p.rgb);
    object('<< /Type /XObject /Subtype /Image /Width ${p.width} /Height ${p.height} /ColorSpace /DeviceRGB '
        '/BitsPerComponent 8 /Filter /FlateDecode /Length ${data.length} >>', data);
  }
  final xref = length;
  text('xref\n0 ${offsets.length + 1}\n0000000000 65535 f \n');
  for (final o in offsets) {
    text('${o.toString().padLeft(10, '0')} 00000 n \n');
  }
  text('trailer\n<< /Size ${offsets.length + 1} /Root 1 0 R /Info 3 0 R >>\nstartxref\n$xref\n%%EOF\n');
  return out.takeBytes();
}

/// RGBA (as Flutter gives it) to RGB (as the PDF stores it).
Uint8List rgbaToRgb(Uint8List rgba) {
  final rgb = Uint8List(rgba.length ~/ 4 * 3);
  for (var i = 0, j = 0; i < rgba.length; i += 4, j += 3) {
    rgb[j] = rgba[i];
    rgb[j + 1] = rgba[i + 1];
    rgb[j + 2] = rgba[i + 2];
  }
  return rgb;
}
