import 'package:filee_engine/filee_engine.dart';
import 'package:test/test.dart';

void main() {
  test('code converter: names and places, silent a, n before p/b/m and h', () {
    expect(toLatin('सुनीता देवी'), 'sunita devi');
    expect(toLatin('रामेश्वर प्रसाद'), 'rameshwar prasad');
    expect(toLatin('इंफाल'), 'imphal');
    expect(toLatin('गुरप्रीत सिंह').endsWith('singh'), isTrue);
    expect(toLatin('कृष्ण'), 'krishna');
    expect(toLatin('जयपुर'), 'jaipur');
    expect(toLatin('मकान २४'), 'makan 24');
    expect(toLatin('Rajesh'), 'Rajesh');
  });

  test('code converter gets most of the test set', () {
    final ok = translitCases.where((c) => c.accepts(toLatin(c.devanagari))).length;
    expect(ok, greaterThanOrEqualTo(33));
  });

  test("Nano's spelling is kept unless it loses letters", () {
    expect(pickLatin('lakhnau', 'Lucknow'), 'Lucknow');
    expect(pickLatin('men rod', 'Main Road'), 'Main Road');
    expect(pickLatin('esabiai', 'SBI'), 'SBI');
    expect(pickLatin('mohammad ashik', 'Mohammad Aak'), 'mohammad ashik');
    expect(pickLatin('ibomcha singh', 'Ibama Singh'), 'ibomcha singh');
    expect(pickLatin('tiruchirapalli', 'Trichy'), 'tiruchirapalli');
    expect(pickLatin('sunita devi', 'सुनीता देवी'), 'sunita devi');
    expect(pickLatin('sunita devi', ''), 'sunita devi');
    expect(pickLatin('vijay lakshmi', 'Vijayalakshmi'), 'Vijayalakshmi');
  });

  test('name and text answers in Devanagari are kept in English block letters', () {
    SkillField field(String type) =>
        SkillField(id: 'x', type: type, label: const Bilingual('x', 'x'), box: const FormBox(0, 0, 0.1, 0.1));
    final name = field('name'), text = field('text');
    expect(validateAnswer(name, 'सुनीता देवी'), const Ok('SUNITA DEVI'));
    expect(validateAnswer(text, 'इंफाल'), const Ok('IMPHAL'));
  });
}
