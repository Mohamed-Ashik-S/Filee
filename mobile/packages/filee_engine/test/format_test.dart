import 'package:filee_engine/filee_engine.dart';
import 'package:test/test.dart';

// Same cases as tests/logic.test.js, so the web and mobile engines agree.
void main() {
  final now = DateTime(2026, 11, 30);
  SkillField field(String type, {String id = 'x', List<ChoiceOption> options = const []}) =>
      SkillField(id: id, type: type, label: const Bilingual('x', 'x'), box: const FormBox(0, 0, 0.1, 0.1), options: options);
  Checked v(String type, String text, {String id = 'x'}) => validateAnswer(field(type, id: id), text, now);
  String ok(String type, String text, {String id = 'x'}) => (v(type, text, id: id) as Ok).value;
  String err(String type, String text, {String id = 'x'}) => (v(type, text, id: id) as Bad).error;

  /// A valid-looking Aadhaar number for tests: 11 digits plus the Verhoeff check digit.
  String aadhaar(String first11) => '$first11${verhoeffCheckDigit(first11)}';

  test('digits from spoken words and Devanagari', () {
    expect(digitsFrom('nine eight seven six'), '9876');
    expect(digitsFrom('९८७६ ५४३२१०'), '9876543210');
    expect(digitsFrom('double five three'), '553');
    expect(digitsFrom('नौ आठ सात'), '987');
  });

  test('dates become DD/MM/YYYY', () {
    expect(parseDate('15 March 1950', now), '15/03/1950');
    expect(parseDate('March 5th, 1962', now), '05/03/1962');
    expect(parseDate('15/3/1950', now), '15/03/1950');
    expect(parseDate('15-03-50', now), '15/03/1950');
    expect(parseDate('15031950', now), '15/03/1950');
    expect(parseDate('१५ मार्च १९५०', now), '15/03/1950');
    expect(parseDate('one five zero three one nine five zero', now), '15/03/1950');
    expect(parseDate('31 February 1950', now), isNull);
    expect(parseDate('hello', now), isNull);
  });

  test('future birth date is rejected', () {
    expect(err('date', '1 January 2030', id: 'dob'), 'errFuture');
    expect(ok('date', '1 January 2030', id: 'visit_date'), '01/01/2030');
  });

  test('age is worked out from the date of birth', () {
    expect(ageFromDob('15/03/1950', now), 76);
    expect(ageFromDob('15/12/1950', now), 75);
    expect(ageFromDob('30/11/1950', now), 76);
    expect(ageFromDob('01/01/2026', now), 0);
    expect(ageFromDob('', now), isNull);
    expect(ageFromDob('31/12/2030', now), isNull);
  });

  test('amount in words, Indian system', () {
    expect(amountInWords('5000'), 'FIVE THOUSAND RUPEES ONLY');
    expect(amountInWords('50000'), 'FIFTY THOUSAND RUPEES ONLY');
    expect(amountInWords('125000'), 'ONE LAKH TWENTY FIVE THOUSAND RUPEES ONLY');
    expect(amountInWords('10000000'), 'ONE CRORE RUPEES ONLY');
    expect(amountInWords('1999'), 'ONE THOUSAND NINE HUNDRED NINETY NINE RUPEES ONLY');
    expect(amountInWords('50000', bare: true), 'FIFTY THOUSAND');
    expect(amountInWords('50000', bare: true, rupees: true), 'FIFTY THOUSAND RUPEES');
    expect(amountInWords('7650', bare: true, rupees: true), 'SEVEN THOUSAND SIX HUNDRED FIFTY RUPEES');
    expect(amountInWords('0'), isNull);
    expect(amountInWords('abc'), isNull);
    expect(todayDdMmYyyy(DateTime(2026, 11, 5)), '05/11/2026');
  });

  test('phone checks', () {
    expect(ok('phone', '98765 43210'), '9876543210');
    expect(ok('phone', '+91 9876543210'), '9876543210');
    expect(ok('phone', '09876543210'), '9876543210');
    expect(err('phone', '12345 67890'), 'errPhone');
    expect(err('phone', '98765'), 'errPhone');
  });

  test('aadhaar length and checksum, pincode', () {
    final good = aadhaar('23412341234');
    expect(aadhaarValid(good), isTrue);
    expect(ok('aadhaar', RegExp(r'.{4}').allMatches(good).map((m) => m[0]).join(' ')), good);
    expect(err('aadhaar', '1234 5678'), 'errAadhaar');
    // Stricter than the web version: a wrong check digit, or a first digit of 0 or 1, is caught.
    final wrongCheck = '${good.substring(0, 11)}${(int.parse(good[11]) + 1) % 10}';
    expect(err('aadhaar', wrongCheck), 'errAadhaarCheck');
    expect(err('aadhaar', '1234 5678 9012'), 'errAadhaarCheck');
    expect(ok('pincode', '560 001'), '560001');
    expect(err('pincode', '5600'), 'errPincode');
    expect(err('pincode', '060001'), 'errPincode'); // no Indian PIN starts with 0
  });

  test('verhoeff known values', () {
    expect(verhoeffValid('2363'), isTrue);
    expect(verhoeffValid('2364'), isFalse);
    expect(verhoeffCheckDigit('236'), 3);
  });

  test('PAN check', () {
    expect(ok('pan', 'a b c p e one two three four f'), 'ABCPE1234F');
    expect(err('pan', 'ABCDE1234F'), 'errPan'); // 4th letter must be a holder type
    expect(err('pan', 'ABCP1234F'), 'errPan');
  });

  test('numbers and amounts', () {
    expect(ok('number', '5,000'), '5000');
    expect(ok('number', '5 thousand'), '5000');
    expect(ok('number', '2 lakh'), '200000');
    expect(ok('number', 'दो लाख'), '200000');
    expect(err('number', 'no idea'), 'errNumber');
  });

  test('names are capitalised and cleaned', () {
    expect(ok('name', 'ramesh kumar'), 'RAMESH KUMAR');
    expect(ok('name', 'sita 123 devi'), 'SITA DEVI');
    expect(ok('name', 'रमेश कुमार'), 'RAMESH KUMAR'); // our forms are in English
    expect(err('name', '12'), 'errName');
  });

  test('choices match English, Hindi and synonyms', () {
    final f = field('choice', options: const [
      ChoiceOption('Male', 'पुरुष', ['male', 'man']),
      ChoiceOption('Female', 'महिला', ['female', 'woman']),
    ]);
    Checked pick(String s) => validateAnswer(f, s, now);
    expect(pick('I am a woman'), const Ok('Female'));
    expect(pick('महिला'), const Ok('Female'));
    expect(pick('male'), const Ok('Male'));
    expect(pick('2'), const Ok('Female'));
    expect(pick('banana'), const Bad('errChoice'));
    expect(localValue(f, 'Female', Lang.hi), 'महिला');
  });

  test('email and IFSC parsing', () {
    expect(ok('email', 'ramesh at gmail dot com'), 'ramesh@gmail.com');
    expect(ok('email', 'Ramesh.K@Gmail.com'), 'ramesh.k@gmail.com');
    expect(err('email', 'not an email'), 'errEmail');
    expect(ok('ifsc', 'S B I N zero zero zero one two three four'), 'SBIN0001234');
    expect(ok('ifsc', 'sbin0001234'), 'SBIN0001234');
    expect(err('ifsc', 'SBIN1001234'), 'errIfsc');
    expect(err('ifsc', 'SBIN000'), 'errIfsc');
  });

  test('display adds spaces to long numbers', () {
    expect(displayValue(field('aadhaar'), '234123412341'), '2341 2341 2341');
    expect(displayValue(field('phone'), '9876543210'), '98765 43210');
    expect(speakableDigits('987'), '9, 8, 7');
  });

  test('numbers are masked before any model sees them', () {
    expect(maskNumbers('my number is 9876543210 ok'), 'my number is [number] ok');
    expect(maskNumbers('it is nine eight seven six five'), 'it is [number]');
    expect(maskNumbers('आधार २३४१ २३४१ २३४१ है'), 'आधार [number] है');
    expect(maskNumbers('call 98765-43210.'), 'call [number].');
    expect(maskNumbers('(98765 43210).'), '([number]).');
    expect(maskNumbers('double five three two please'), '[number] please');
    expect(maskNumbers('नंबर नौ आठ दो पाँच है'), 'नंबर [number] है');
    // short numbers and ordinary words stay: an age, a house number, "do" in Hinglish
    expect(maskNumbers('I am 76 years old'), 'I am 76 years old');
    expect(maskNumbers('do din pehle'), 'do din pehle');
    expect(maskNumbers('house 12, lane 4'), 'house 12, lane 4');
  });

  test('voice commands in English and Hindi', () {
    expect(parseCommand('Repeat.'), Command.repeat);
    expect(parseCommand('दोबारा'), Command.repeat);
    expect(parseCommand('skip'), Command.skip);
    expect(parseCommand('छोड़ो'), Command.skip);
    expect(parseCommand('Go back'), Command.back);
    expect(parseCommand('हाँ'), Command.yes);
    expect(parseCommand('नहीं'), Command.no);
    expect(parseCommand('Ramesh Kumar'), isNull);
    expect(parseCommand("I don't know"), Command.later);
    expect(parseCommand('I do not have it.'), Command.later);
    expect(parseCommand('पता नहीं'), Command.later);
    expect(parseCommand('Where do I find this?'), Command.help);
    expect(parseCommand('मदद'), Command.help);
    expect(parseCommand('no'), Command.no);
  });

  test('every message has Hindi', () {
    for (final k in Messages.keys) {
      expect(Messages.hasHindi(k), isTrue, reason: 'no Hindi for $k');
    }
    expect(Messages.get('confirmSpeak', Lang.en, {'digits': '9, 8'}), 'I heard 9, 8. Is that correct? Say yes or no.');
  });
}
