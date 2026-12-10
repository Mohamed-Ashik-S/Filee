import 'package:filee_engine/filee_engine.dart';
import 'package:test/test.dart';

import 'library.dart';

void main() {
  test('every library skill loads and passes the checks', () {
    for (final form in library) {
      expect(Skills.problems(form), isEmpty, reason: form.id);
      expect(form.bring.length, greaterThanOrEqualTo(2), reason: '${form.id} has no keep-ready list');
    }
  });

  test('skill extras are read', () {
    final manipur = byId('manipur-old-age-pension');
    SkillField f(String id) => manipur.fields.firstWhere((x) => x.id == id);
    expect(f('age').derive?.kind, 'age');
    expect(f('age').derive?.from, 'dob');
    expect(f('aadhaar').cells, 12);
    expect(f('address').rows.length, 2);
    expect(f('gender').optionBoxes.containsKey('Female'), isTrue);
    expect(f('ifsc').helpOpen, isTrue);
    expect(manipur.askable.any((x) => x.id == 'age'), isFalse);

    final au = byId('au-withdrawal-slip');
    expect(au.handSteps.map((s) => s.id), ['sign']);
    final words = au.fields.firstWhere((x) => x.id == 'amount_words').derive!;
    expect(words.bare && words.rupees, isTrue);
    expect(au.sample, isFalse);
  });

  test('skill checks catch bad boxes and duplicates', () {
    final good = byId('old-age-pension');
    final bad = good.withFields([...good.fields, good.fields[0].copyWith(box: const FormBox(0.9, 0.9, 0.2, 0.2))]);
    final p = Skills.problems(bad);
    expect(p.any((x) => x.startsWith('duplicate id')), isTrue, reason: '$p');
    expect(p.any((x) => x.startsWith('box out of range')), isTrue, reason: '$p');
  });

  test('form library keyword matching', () {
    expect(matchForm(library, 'I need a pension form')?.id, 'manipur-old-age-pension');
    expect(matchForm(library, 'open a bank account')?.id, 'bank-account');
    expect(matchForm(library, 'वृद्धावस्था पेंशन')?.id, 'manipur-old-age-pension');
    expect(matchForm(library, 'I want to withdraw money')?.id, 'au-withdrawal-slip');
    expect(matchForm(library, 'पैसे निकालना')?.id, 'au-withdrawal-slip');
    expect(matchForm(library, 'passport'), isNull);
  });

  test('change requests find the right field', () {
    final bank = byId('bank-account');
    expect(bank.fields[findFieldByText(bank.fields, 'change address')].id, 'address');
    expect(bank.fields[findFieldByText(bank.fields, 'change father name')].id, 'father_name');
    expect(bank.fields[findFieldByText(bank.fields, 'edit 6')].id, 'aadhaar');
    expect(findFieldByText(bank.fields, 'change the weather'), -1);

    final au = byId('au-withdrawal-slip');
    String? which(String t) {
      final i = findFieldByText(au.fields, t);
      return i >= 0 ? au.fields[i].id : null;
    }

    expect(which('खाता नंबर बदलो'), 'bank_account');
    expect(which('खाताधारक का नाम बदलो'), 'full_name');
    expect(which('नाम बदलो'), 'full_name');
    expect(which('शाखा बदलो'), 'branch');
    expect(which('राशि बदलो'), 'amount');
    expect(which('change account number'), 'bank_account');
    expect(which('shaakha badlo'), 'branch');
    expect(which('khata number badlo'), 'bank_account');
    expect(which('naam badlo'), 'full_name');
    expect(which('rashi badlo'), 'amount');
    expect(isChangeRequest('shaakha badlo'), isTrue);
  });
}
