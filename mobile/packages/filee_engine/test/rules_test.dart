import 'dart:math' as math;
import 'dart:typed_data';

import 'package:filee_engine/filee_engine.dart';
import 'package:test/test.dart';

// A drawn slip, 1000 x 400: a name row with a label cell, 10 digit boxes, a date slot, a "Rs." line, and a table.
const w = 1000, h = 400;

Uint8List draw() {
  final p = Uint8List(w * h)..fillRange(0, w * h, 250);
  void hline(int y, int x1, int x2) {
    for (var t = 0; t < 2; t++) {
      p.fillRange((y + t) * w + x1, (y + t) * w + x2, 10);
    }
  }

  void vline(int x, int y1, int y2) {
    for (var y = y1; y < y2; y++) {
      p.fillRange(y * w + x, y * w + x + 2, 10);
    }
  }

  hline(60, 40, 960);
  hline(120, 40, 960);
  hline(180, 40, 960);
  vline(40, 60, 180);
  vline(300, 60, 180);
  vline(960, 60, 180);
  for (var x = 300; x <= 620; x += 32) {
    vline(x, 120, 180);
  }
  hline(300, 620, 900); // the line after "Rs."
  return p;
}

OcrLine line(String text, int x1, int y1, int x2, int y2) => OcrLine(text, FormBox(x1 / w, y1 / h, (x2 - x1) / w, (y2 - y1) / h));

SkillField field(String id, String label, String type) =>
    SkillField(id: id, type: type, label: Bilingual(label, label), question: Bilingual(label, label), box: const FormBox(0, 0, 0.1, 0.05));

void main() {
  test('finds the ruled lines', () {
    final r = findRules(draw(), w, h);
    expect(r.horizontal.length, 4);
    expect(r.vertical.length, 13);
  });

  test('digit boxes, table cell, blank line, and fields that are not asked', () {
    final page = OcrPage(w, h, [
      line('Date', 660, 20, 710, 34),
      line('DD| MMIYYYY', 780, 20, 900, 34),
      line('Name of the Account Holder', 50, 80, 290, 96),
      line('Account Number', 50, 140, 200, 156),
      line('Please pay Rupees', 50, 230, 250, 244),
      line('RS. ₹', 560, 286, 610, 300),
    ]);
    final read = FormSkill(id: 'x', title: const Bilingual('Slip'), image: 'x', fields: [
      field('date', 'Date', 'date'),
      field('account_number', 'Account Number', 'number'),
      field('name', 'Account Holder Name', 'name'),
      field('account_number_2', 'Account Number (second field)', 'number'),
      field('bank_name', 'Bank Name', 'text'),
      field('amount', 'Amount', 'number'),
      field('office', 'For Bank Use Only', 'text'),
      field('sig', 'Signature of Account Holder', 'text'),
    ]);
    final (form, unplaced) = placeFields(read, page, findRules(draw(), w, h));
    final by = {for (final f in form.fields) f.id: f};
    expect(by.keys.toSet(), {'date', 'account_number', 'name', 'amount'});
    expect(unplaced, isEmpty);
    expect(form.handSteps.single.id, 'sign');
    expect(by['date']!.derive?.kind, 'today');
    expect(by['date']!.erase, isTrue);
    expect(by['account_number']!.cells, 10);
    expect(by['account_number']!.box.x, closeTo(0.301, 0.003));
    expect(by['account_number']!.box.w, closeTo(0.32, 0.005));
    expect(by['name']!.box.x, closeTo(0.307, 0.01)); // the cell right of the label
    expect(by['amount']!.box.x, closeTo(0.62, 0.02)); // on the line after "Rs."
    expect(by['amount']!.box.y + by['amount']!.box.h, closeTo(0.752, 0.01));
    expect(Skills.problems(form), isEmpty);
  });

  test('a garbled date slot is still found, and cash-counting words are not asked', () {
    final page = OcrPage(w, h, [
      line('Date', 300, 20, 350, 34),
      line('bD}MM}yyyy', 420, 20, 520, 34),
      line('Denom', 750, 20, 800, 34),
      line('Count', 850, 20, 900, 34),
    ]);
    final read = FormSkill(id: 'x', title: const Bilingual('Slip'), image: 'x', fields: [
      field('date', 'Date', 'date'),
      field('count', 'Count', 'number'),
      field('total', 'Total', 'number'),
    ]);
    final (form, _) = placeFields(read, page);
    expect(form.fields.map((f) => f.id), ['date']);
    expect(form.fields.single.box.x, closeTo(0.41, 0.02));
    expect(form.fields.single.erase, isTrue);
  });

  test('misread labels, box rows the model missed, table columns, and no words without a words line', () {
    // a drawn deposit slip: a row of 8 boxes beside "Date", a table with a heading and three empty rows
    final p = Uint8List(w * h)..fillRange(0, w * h, 250);
    void hline(int y, int x1, int x2) {
      for (var t = 0; t < 2; t++) {
        p.fillRange((y + t) * w + x1, (y + t) * w + x2, 10);
      }
    }

    void vline(int x, int y1, int y2) {
      for (var y = y1; y < y2; y++) {
        p.fillRange(y * w + x, y * w + x + 2, 10);
      }
    }

    hline(30, 200, 458);
    hline(70, 200, 458);
    for (var x = 200; x <= 456; x += 32) {
      vline(x, 30, 70);
    }
    for (final y in [120, 160, 200, 240, 280]) {
      hline(y, 40, 960);
    }
    for (final x in [40, 600, 958]) {
      vline(x, 120, 280);
    }
    final page = OcrPage(w, h, [
      line('Date/', 120, 42, 180, 58),
      line('Cash/Cheque Details', 200, 132, 420, 148),
      line('Acount No', 40, 320, 140, 336),
      line('Total Rupees', 420, 340, 560, 356),
    ]);
    final read = FormSkill(id: 'x', title: const Bilingual('Slip'), image: 'x', fields: [
      field('details', 'Cash/Cheque Details', 'text'),
      field('account_number', 'Account No.', 'number'),
      field('rupees_in_words', 'Rupees (in words)', 'text'),
    ]);
    final (form, unplaced) = placeFields(read, page, findRules(p, w, h));
    final by = {for (final f in form.fields) f.id: f};
    expect(by.keys.toSet(), {'details', 'account_number', 'date'});
    expect(unplaced, isEmpty);
    expect(by['date']!.cells, 8);
    expect(by['date']!.derive?.kind, 'today');
    expect(by['details']!.box.y * h, inInclusiveRange(160, 200)); // the first row under the heading
  });

  test('cuts a small form out of a big sheet, and leaves a full page alone', () {
    final small = OcrPage(1000, 1000, [line('Name of the holder', 100, 160, 400, 170), line('Account Number', 100, 200, 900, 210)]);
    final box = contentCrop(small)!;
    expect(box.h, lessThan(0.2));
    expect(box.y, lessThan(0.4));
    final full = OcrPage(1000, 1000, [line('Top of the form', 20, 10, 980, 30), line('Bottom of the form', 20, 370, 500, 399)]);
    expect(contentCrop(full), isNull);
  });

  test('leaning tick boxes are found, round letters and filled blocks are not', () {
    const w = 1000, h = 600;
    final gray = Uint8List(w * h)..fillRange(0, w * h, 255);
    void dot(int x, int y) {
      for (var dx = 0; dx < 3; dx++) {
        gray[y * w + x + dx] = 0;
      }
    }

    // a leaning square at (100, 100), a circle at (300, 100), a filled block at (500, 100), 40 pixels each
    for (var i = 0; i <= 40; i++) {
      dot(100 + i, 100);
      dot(106 + i, 140);
      dot(100 + i * 6 ~/ 40, 100 + i);
      dot(140 + i * 6 ~/ 40, 100 + i);
    }
    for (var a = 0; a < 360; a++) {
      dot(320 + (20 * math.cos(a * math.pi / 180)).round(), 120 + (20 * math.sin(a * math.pi / 180)).round());
    }
    for (var y = 100; y < 140; y++) {
      gray.fillRange(y * w + 500, y * w + 540, 0);
    }
    final ticks = findRules(gray, w, h).ticks;
    expect(ticks.length, 1);
    expect(ticks.single.x, closeTo(0.1, 0.005));
  });

  test('trimming the border keeps lines and tick boxes that run past the print', () {
    const page = OcrPage(1000, 1000, [OcrLine('Name of the applicant', FormBox(0.2, 0.2, 0.3, 0.03))]);
    const rules = PageRules([Rule(0.5, 0.2, 0.8)], [], [FormBox(0.85, 0.3, 0.04, 0.04)]);
    final box = contentCrop(page, rules, 0.98)!;
    expect(box.x + box.w, greaterThan(0.89));
    expect(box.y + box.h, greaterThan(0.5));
  });
}
