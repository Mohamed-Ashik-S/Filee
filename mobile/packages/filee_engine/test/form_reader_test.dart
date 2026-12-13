import 'dart:io';

import 'package:filee_engine/filee_engine.dart';
import 'package:test/test.dart';

void main() {
  final au = Skills.parse(File('../../../public/forms/au-withdrawal-slip.json').readAsStringSync());

  test('reads fenced or wrapped JSON', () {
    expect(parseReaderJson('```json\n{"a": 1}\n```'), {'a': 1});
    expect(parseReaderJson('Here it is: {"a": 1} done'), {'a': 1});
    expect(() => parseReaderJson('no json'), throwsFormatException);
    // cut off in the middle of the third field: the first two are kept
    final cut = parseReaderJson('{"title_en": "T", "fields": [{"label_en": "A", "box_2d": [1, 2, 3, 4]}, '
        '{"label_en": "B", "options": [{"en": "x"}]}, {"label_en": "C", "ty') as Map;
    expect((cut['fields'] as List).map((f) => f['label_en']), ['A', 'B']);
  });

  test('an answer wrapped in a list is read', () {
    final f = formFromReader(parseReaderJson('[{"title_en": "Slip", "fields": [{"label_en": "Name", "box_2d": [1, 2, 30, 400]}]}]'), image: 'x');
    expect(f.fields.single.id, 'name');
    expect(f.title.en, 'Slip');
  });

  test('tick boxes listed one by one become one question', () {
    final f = formFromReader({
      'fields': [
        {'label_en': 'Mode of transaction Cash', 'label_hi': 'लेनदेन का तरीका नकद', 'type': 'choice'},
        {'label_en': 'Mode of transaction Cheque', 'label_hi': 'लेनदेन का तरीका चेक', 'type': 'choice'},
        {'label_en': 'Mode of transaction Online transfer', 'label_hi': 'लेनदेन का तरीका ऑनलाइन', 'type': 'choice'},
        {'label_en': 'Place', 'type': 'text'},
      ],
    }, image: 'x');
    expect(f.fields.map((x) => x.id), ['mode_of_transaction', 'place']);
    expect(f.fields.first.options.map((o) => o.en), ['Cash', 'Cheque', 'Online transfer']);
    expect(f.fields.first.label.hi, 'लेनदेन का तरीका');
  });

  test('questions are asked plainly', () {
    String ask(String label) => formFromReader({
          'fields': [
            {'label_en': label}
          ]
        }, image: 'x').fields.single.question.en;
    expect(ask('Category'), 'What is your category?');
    expect(ask("Applicant's Name (in clear letters)"), 'What is your name?');
    expect(ask("Father's Name"), "What is your father's name?");
    expect(ask('PAN No.'), 'What is your PAN number?');
    expect(ask('Amount (Rs.)'), 'What is the amount?');
  });

  test('turns the reader output into a safe form', () {
    final f = formFromReader({
      'title_en': 'Slip',
      'fields': [
        {'label_en': 'Name', 'label_hi': 'नाम', 'type': 'name', 'box_2d': [100, 200, 150, 900]},
        {'label_en': 'Name', 'type': 'weird', 'box_2d': [200, 200, 250, 900]},
        {'label_en': 'No box', 'label_hi': 'खाना', 'type': 'text'},
        {'label_en': 'Gender', 'type': 'choice', 'options': ['Male'], 'box_2d': [300, 200, 350, 900]},
      ],
    }, image: 'photo.jpg');
    expect(f.fields.map((x) => x.id), ['name', 'name_2', 'no_box', 'gender']);
    expect(f.fields[0].box, const FormBox(0.2, 0.1, 0.7, 0.05));
    expect(f.fields[1].type, 'text');
    expect(f.fields[2].question.hi, 'खाना क्या है?'); // written by code
    expect(f.fields[3].type, 'text'); // one option is not a choice
    expect(Skills.problems(f), isEmpty);
    expect(() => formFromReader({'fields': []}, image: 'x'), throwsFormatException);
  });

  test('a perfect reading scores full marks, an empty one none', () {
    final s = scoreFormRead(au, au);
    expect(s.found, s.total);
    expect(s.placed, s.total);
    expect(s.typed, s.total);
    expect(s.extra, 0);
    final none = scoreFormRead(au, formFromReader({
      'fields': [
        {'label_en': 'Favourite colour', 'box_2d': [0, 0, 10, 100]}
      ]
    }, image: 'x'));
    expect(none.found, 0);
    expect(none.extra, 1);
  });
}
