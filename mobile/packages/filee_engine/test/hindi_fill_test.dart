import 'package:filee_engine/filee_engine.dart';
import 'package:test/test.dart';

void main() {
  test('only a plain request switches Hindi writing on or off', () {
    expect(hindiFillCommand('Write it in Hindi.'), true);
    expect(hindiFillCommand('please fill the form in Hindi'), true);
    expect(hindiFillCommand('हिंदी में लिखें'), true);
    expect(hindiFillCommand('write in English'), false);
    expect(hindiFillCommand('I am a Hindi teacher'), null);
    expect(hindiFillCommand('Hindi'), null);
  });

  test('a usable Hindi answer is Devanagari and keeps the numbers', () {
    expect(pickHindi('Mohamed Ashik', 'मोहम्मद आशिक'), 'मोहम्मद आशिक');
    expect(pickHindi('12 Gandhi Road', '१२ गांधी रोड'), '12 गांधी रोड');
    expect(pickHindi('12 Gandhi Road', 'गांधी रोड'), null);
    expect(pickHindi('Indian', 'Indian'), null);
    expect(pickHindi('Indian', ''), null);
  });

  test('amounts in Hindi words', () {
    expect(hindiNumberWords('25000'), 'पच्चीस हज़ार');
    expect(hindiNumberWords('101'), 'एक सौ एक');
    expect(hindiNumberWords('12345678'), 'एक करोड़ तेईस लाख पैंतालीस हज़ार छह सौ अठहत्तर');
    expect(hindiNumberWords('12.5'), null);
  });

  test('Hindi goes on the form only where letters are written', () {
    const box = FormBox(0.1, 0.1, 0.3, 0.05);
    const q = Bilingual('?', '?');
    const form = FormSkill(id: 'f', title: Bilingual('F', 'F'), image: 'x', fields: [
      SkillField(id: 'name', type: 'name', label: Bilingual('Name', 'नाम'), question: q, box: box),
      SkillField(id: 'amount', type: 'number', label: Bilingual('Amount', 'राशि'), question: q, box: box),
      SkillField(id: 'words', type: 'text', label: Bilingual('In words', 'शब्दों में'), question: q, box: box,
          derive: Derive(from: 'amount', kind: 'words', bare: true, rupees: true)),
      SkillField(id: 'gender', type: 'choice', label: Bilingual('Gender', 'लिंग'), question: q, box: box,
          options: [ChoiceOption('Male', 'पुरुष', ['male']), ChoiceOption('Female', 'महिला', ['female'])],
          optionBoxes: {'Male': box}),
    ]);
    expect(needsHindi(form.fields[0], 'RAVI'), true);
    expect(needsHindi(form.fields[1], '500'), false);
    final out = hindiValues(form, {'name': 'RAVI', 'amount': '500', 'words': 'FIVE HUNDRED', 'gender': 'Male'}, {'name': 'रवि'});
    expect(out, {'name': 'रवि', 'amount': '500', 'words': 'पाँच सौ', 'gender': 'Male'});
  });
}
