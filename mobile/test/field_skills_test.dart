// Photographed forms get the rules built-in forms carry (same cases as tests/logic.test.js).
import 'package:flutter_test/flutter_test.dart';
import 'package:fillyyy/gemini.dart';

void main() {
  test('a blank put one line below its label is pulled back onto the line', () {
    Map box(List<int> label, List<int> blank) => (cleanForm({'fields': [
          {'label_en': "Father's Name", 'type': 'name', 'label_box_2d': label, 'box_2d': blank},
        ]})['fields'] as List).first['box'] as Map;
    expect(box([500, 100, 520, 300], [522, 320, 542, 700])['y'], closeTo(0.5, 0.0001));
    expect(box([500, 100, 520, 300], [522, 100, 542, 700])['y'], closeTo(0.522, 0.0001)); // below its label: left alone
  });

  test('cash counts are dropped, date is today, words follow the amount, age follows birth', () {
    const b = [100, 100, 200, 200];
    final form = cleanForm({'fields': [
      {'label_en': 'Date', 'type': 'date', 'box_2d': b},
      {'label_en': 'Amount (Rs.)', 'type': 'number', 'box_2d': b},
      {'label_en': 'Please pay to me of Rupees', 'type': 'text', 'box_2d': b},
      {'label_en': '500', 'type': 'number', 'box_2d': b},
      {'label_en': 'Denomination', 'type': 'number', 'box_2d': b},
      {'label_en': 'Date of Birth', 'type': 'date', 'box_2d': b},
      {'label_en': 'Age', 'type': 'number', 'box_2d': b},
    ]});
    final d = {for (final f in form['fields'] as List) f['id']: f['derive']};
    expect(d.keys.toList(), ['date', 'amount_rs', 'please_pay_to_me_of_rupees', 'date_of_birth', 'age']);
    expect(d['date'], {'as': 'today'});
    expect((d['please_pay_to_me_of_rupees'] as Map)['from'], 'amount_rs');
    expect(d['date_of_birth'], isNull);
    expect(d['age'], {'from': 'date_of_birth', 'as': 'age'});
  });
}
