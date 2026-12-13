import 'dart:convert';
import 'dart:io';

import 'package:filee_engine/filee_engine.dart';
import 'package:test/test.dart';

// Uses what the phone saved (bench/formread): the text recognizer's lines and Gemini Nano's reading of the photo.
void main() {
  final dir = '../../bench/formread';
  final nano = {for (final r in jsonDecode(File('$dir/nano-photo.json').readAsStringSync()) as List) r['form']: r['raw'] as String};

  for (final id in ['au-withdrawal-slip', 'manipur-old-age-pension']) {
    test('$id: boxes from the text recognizer', () {
      final truth = Skills.parse(File('../../../public/forms/$id.json').readAsStringSync());
      final page = OcrPage.fromJson(jsonDecode(File('$dir/ocr-$id.json').readAsStringSync()) as Map);
      final read = formFromReader(parseReaderJson(nano[id]!), image: 'x');
      final before = scoreFormRead(truth, read);
      final (placed, unplaced) = placeFields(read, page);
      final after = scoreFormRead(truth, placed);
      print('$id: Nano boxes: $before; placed from text: $after; unplaced ${unplaced.toList()}');
      for (final f in placed.fields) {
        final b = f.box;
        print('  ${f.id.padRight(28)} ${b.x.toStringAsFixed(3)} ${b.y.toStringAsFixed(3)} ${(b.x + b.w).toStringAsFixed(3)} ${(b.y + b.h).toStringAsFixed(3)}');
      }
      expect(after.placed, greaterThan(before.placed));
      expect(Skills.problems(placed), isEmpty);
    });
  }
}
