import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:filee/export/pdf_writer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('writes a valid PDF: header, pages, images, cross-reference table', () {
    final red = Uint8List.fromList(List.generate(4 * 3 * 3, (i) => i % 3 == 0 ? 255 : 0));
    final pdf = buildImagePdf([PdfImagePage(4, 3, red), PdfImagePage(4, 3, red)], title: 'Test (form)');
    final text = latin1.decode(pdf);
    expect(text.startsWith('%PDF-1.4'), isTrue);
    expect(text.trimRight().endsWith('%%EOF'), isTrue);
    expect(text, contains('/Count 2'));
    expect(RegExp('/Subtype /Image').allMatches(text).length, 2);
    expect(text, contains(r'/Title (Test \(form\))'));
    expect(text, contains('/MediaBox [0 0 841.89 595.28]')); // a wide picture gets a sideways page
    // Every offset in the xref table points at its "n 0 obj".
    final xref = int.parse(RegExp(r'startxref\n(\d+)').firstMatch(text)![1]!);
    final rows = text.substring(xref).split('\n').skip(3).takeWhile((l) => l.endsWith(' n ')).toList();
    for (var i = 0; i < rows.length; i++) {
      final at = int.parse(rows[i].substring(0, 10));
      expect(text.substring(at).startsWith('${i + 1} 0 obj'), isTrue, reason: 'object ${i + 1}');
    }
    // The image data inflates back to the pixels.
    final start = text.indexOf('stream\n', text.indexOf('/Subtype /Image')) + 7;
    final len = int.parse(RegExp(r'/Length (\d+) >>\nstream').allMatches(text).elementAt(1).group(1)!);
    expect(ZLibCodec().decode(pdf.sublist(start, start + len)), red);
  });

  test('RGBA to RGB drops alpha', () {
    expect(rgbaToRgb(Uint8List.fromList([1, 2, 3, 255, 4, 5, 6, 255])), [1, 2, 3, 4, 5, 6]);
  });
}
