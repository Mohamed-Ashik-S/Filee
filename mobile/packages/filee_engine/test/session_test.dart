import 'package:filee_engine/filee_engine.dart';
import 'package:test/test.dart';

import 'library.dart';

void main() {
  final now = DateTime(2026, 11, 30);
  Session session(String id) => Session(byId(id), today: () => now);
  String? askingFor(Session s) => switch (s.current.prompt) { Ask(:final field) => field.id, _ => null };

  test('guided flow fills the withdrawal slip, numbers need a yes', () {
    final s = session('au-withdrawal-slip');
    final asked = <String>[];
    const answers = {'full_name': 'ramesh kumar', 'bank_account': 'one two three four five six', 'branch': 'jaipur', 'amount': '5 thousand'};
    var guard = 0;
    while (s.current.prompt is Ask && guard++ < 20) {
      final f = (s.current.prompt as Ask).field;
      asked.add(f.id);
      final t = s.handle(answers[f.id] ?? 'test');
      if (t.prompt is Confirm) {
        expect(confirmTypes, contains(f.type));
        s.handle('haan');
      }
    }
    expect(s.current.prompt, const Review());
    expect(asked.contains('amount_words') || asked.contains('date'), isFalse, reason: 'derived fields are never asked');

    final v = s.values();
    expect(v['bank_account'], '123456');
    expect(v['amount'], '5000');
    expect(v['amount_words'], 'FIVE THOUSAND RUPEES');
    expect(v['date'], '30/11/2026');
  });

  test('saying no to the read-back asks again, a new number is read back again', () {
    final s = session('old-age-pension');
    while (askingFor(s) != 'mobile') {
      s.handle('skip');
    }
    final t = s.handle('98765 43210');
    expect((t.prompt as Confirm).value, '9876543210');
    expect(s.values()['mobile'], isNull, reason: 'not kept before the yes');
    final no = s.handle('नहीं');
    expect(askingFor(s), 'mobile');
    expect(no.notice, 'sayAgain');
    s.handle('98765 00000');
    final again = s.handle('99999 11111'); // said a new number instead of yes / no
    expect((again.prompt as Confirm).value, '9999911111');
    s.handle('yes');
    expect(s.values()['mobile'], '9999911111');
  });

  test('bad answers are not kept', () {
    final s = session('old-age-pension');
    while (askingFor(s) != 'dob') {
      s.handle('skip');
    }
    expect(s.handle('1 January 2030').notice, 'errFuture');
    expect(askingFor(s), 'dob');
    expect(s.values()['dob'], isNull);
  });

  test('commands repeat, help, later, back', () {
    final s = session('old-age-pension');
    expect(askingFor(s), 'full_name');
    expect((s.handle('repeat').prompt as Ask).field.id, 'full_name');
    s.handle('ramesh');
    expect(askingFor(s), 'father_name');
    s.handle('go back');
    expect(askingFor(s), 'full_name');
    while (askingFor(s) != 'aadhaar') {
      s.handle('skip');
    }
    expect(s.handle('where do I find this').notice, 'help');
    expect(s.handle('pata nahi').notice, 'laterNoted');
    expect(s.laterFields().any((f) => f.id == 'aadhaar'), isTrue);
  });

  test('nothing is final without a yes at the review', () {
    final s = session('manipur-old-age-pension');
    while (s.current.prompt is Ask) {
      s.handle('skip');
    }
    expect(s.current.prompt, const Review());
    expect(s.handle('yes').notice, 'reviewNeedAny'); // nothing answered yet
    expect(s.isFinished, isFalse);
    expect(() => s.finalValues(), throwsStateError);

    // change the date of birth from the review, then come straight back to it
    expect((s.handle('change date of birth').prompt as Ask).field.id, 'dob');
    s.handle('15 March 1950');
    expect(s.current.prompt, const Review());
    expect(s.values()['age'], '76');

    // "change age" goes to the answer the age comes from
    expect((s.edit('age').prompt as Ask).field.id, 'dob');
    s.handle('15 December 1950');
    expect(s.values()['age'], '75');

    expect(s.handle('banana').notice, 'reviewNoMatch');
    expect(s.handle('सब सही').prompt, const Finished());
    expect(s.isFinished, isTrue);
    expect(s.finalValues()['dob'], '15/12/1950');
  });
}
