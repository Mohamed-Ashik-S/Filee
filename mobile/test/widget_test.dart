// The Dart port must follow the same rules as the tested web version (tests/agent.test.js).
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:fillyyy/agent_core.dart';
import 'package:fillyyy/format.dart';
import 'package:fillyyy/models.dart';

class NoUi implements AgentUi {
  @override Future<void> openForm(FormDef form) async {}
  @override Future<void> requestPhoto() async {}
  @override Future<void> findFormOnline(String name) async {}
  @override Future<void> refresh(String fieldId) async {}
  @override Future<void> openKeypad(FieldDef f) async {}
  @override Future<void> showConfirm(List<FieldDef> fields) async {}
  @override Future<void> showGuide(FieldDef f) async {}
  @override Future<void> setLang(String lang) async {}
  @override Future<void> showReview() async {}
  @override Future<void> finish() async {}
}

FormDef load(String id) => FormDef.fromJson(jsonDecode(File('assets/forms/$id.json').readAsStringSync()) as Map);

void main() {
  final au = load('au-withdrawal-slip');
  final ui = NoUi();
  Session fresh() => Session([au, load('manipur-old-age-pension')]);
  FieldDef f(String id) => au.fields.firstWhere((x) => x.id == id);

  test('parsing matches the web version', () {
    expect(digitsFrom('nine eight seven six'), '9876');
    expect(digitsFrom('double five three'), '553');
    expect(parseDate('15 March 1950', DateTime(2026, 11, 30)), '15/03/1950');
    expect(validateAnswer(f('amount'), 'पाँच हज़ार').value, '5000');
    expect(amountInWords('2500', bare: true, rupees: true), 'TWO THOUSAND FIVE HUNDRED RUPEES');
  });

  test('numbers are masked before they leave the phone', () {
    final m = Masker();
    final out = m.mask('account 1234 5678 9012, email ramesh@gmail.com, amount 500');
    expect(out.contains('9012') || out.contains('ramesh@'), false);
    expect(out.contains('<NUM_1>') && out.contains('<EMAIL_1>') && out.contains('amount 500'), true);
    expect(m.unmask('<NUM_1>'), '123456789012');
  });

  test('a full withdrawal: fill, type, confirm, review, finish', () async {
    final s = fresh();
    await execTool(s, 'open_form', {'form_id': 'au-withdrawal-slip'}, ui);
    prepareUserMessage(s, 'मेरा नाम रमेश कुमार सिंह है, पाँच हज़ार चाहिए, ब्रांच टी नगर');
    final r = await execTool(s, 'set_fields', {'fields': [
      {'field_id': 'full_name', 'value': 'रमेश कुमार सिंह'}, {'field_id': 'amount', 'value': '5000'}, {'field_id': 'branch', 'value': 'टी नगर'}]}, ui);
    expect((r.response['results'] as List).every((x) => x['status'] == 'filled'), true);
    expect(s.answers['amount_words'], 'FIVE THOUSAND RUPEES');
    expect((await execTool(s, 'show_review', {}, ui)).response['refused'], true);
    expect(typedValue(s, f('bank_account'), '12345').ok, false);
    expect(typedValue(s, f('bank_account'), '123456789012').ok, true);
    await execTool(s, 'confirm_values', {'field_ids': ['amount']}, ui);
    prepareUserMessage(s, 'haan sahi hai');
    expect(s.unconfirmed.isEmpty, true);
    expect((await execTool(s, 'show_review', {}, ui)).waiting, true);
    expect((await execTool(s, 'finish', {}, ui)).response['refused'], true);
    expect(prepareUserMessage(s, 'हाँ, सब सही है').contains('confirmed the review'), true);
    expect((await execTool(s, 'finish', {}, ui)).response['ok'], true);
    expect(jsonEncode(stateSummary(s)).contains('123456789012'), false);
  });

  test('invented names are rejected, transliterated ones pass and need a spelling check', () async {
    final s = fresh();
    await execTool(s, 'open_form', {'form_id': 'au-withdrawal-slip'}, ui);
    prepareUserMessage(s, 'mujhe paise nikalne hain');
    final bad = await execTool(s, 'set_fields', {'fields': [{'field_id': 'full_name', 'value': 'Gokulnath Ravi'}]}, ui);
    expect((bad.response['results'] as List).first['status'], 'rejected');
    prepareUserMessage(s, 'मेरा नाम रमेश कुमार सिंह है');
    final ok = await execTool(s, 'set_fields', {'fields': [{'field_id': 'full_name', 'value': 'Ramesh Kumar Singh'}]}, ui);
    expect((ok.response['results'] as List).first['status'], 'filled');
    expect(s.unconfirmed.contains('full_name'), true);
    expect(grounded('Mohamed Ashik', ['मेरा नाम मोहम्मद आशिक है']), true);
  });

  test('yes and no inside natural sentences', () {
    for (final t in ['haan', 'haan sahi hai', 'जी हाँ', 'हाँ, सब सही है', 'ok']) { expect(yesNo(t), 'yes', reason: t); }
    for (final t in ['nahi', 'नहीं, गलत है', 'galat hai']) { expect(yesNo(t), 'no', reason: t); }
    expect(yesNo('mera naam Ramesh hai'), null);
  });
}
