// The agent loop with a scripted fake model (same cases as tests/loop.test.js):
// failed tools, long chats, the keypad rule and silent turns.
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:fillyyy/agent_core.dart';
import 'package:fillyyy/models.dart';

class FakeUi implements AgentUi {
  final opened = <String>[];
  bool keypadThrows = false;
  @override Future<void> openForm(FormDef form) async {}
  @override Future<void> requestPhoto() async {}
  @override Future<void> findFormOnline(String name) async {}
  @override Future<void> refresh(String fieldId) async {}
  @override Future<void> openKeypad(FieldDef f) async { opened.add(f.id); if (keypadThrows) throw StateError('screen busy'); }
  @override Future<void> showConfirm(List<FieldDef> fields) async {}
  @override Future<void> showGuide(FieldDef f) async {}
  @override Future<void> setLang(String lang) async {}
  @override Future<void> showReview() async {}
  @override Future<void> finish() async {}
}

FormDef load(String id) => FormDef.fromJson(jsonDecode(File('assets/forms/$id.json').readAsStringSync()) as Map);

/// What Gemini needs: starts with the person, and every function call is answered in the next entry
void expectValidHistory(List<Map<String, dynamic>> contents) {
  expect(contents.first['role'], 'user');
  for (var i = 0; i < contents.length; i++) {
    final calls = (contents[i]['parts'] as List).whereType<Map>().where((p) => p['functionCall'] != null).map((p) => '${p['functionCall']['name']}').toList()..sort();
    if (calls.isEmpty) continue;
    expect(i + 1 < contents.length && contents[i + 1]['role'] == 'user', true, reason: 'call at $i has no answer');
    final answers = (contents[i + 1]['parts'] as List).whereType<Map>().where((p) => p['functionResponse'] != null).map((p) => '${p['functionResponse']['name']}').toList()..sort();
    expect(answers, calls, reason: 'calls at $i are not all answered');
  }
}

Map<String, dynamic> say(String t) => {'text': t};
Map<String, dynamic> call(String name, [Map<String, dynamic> args = const {}]) => {'functionCall': {'name': name, 'args': args}};

/// A fake model that plays a script and checks every conversation it is sent
class FakeModel {
  final Session s;
  final List<List<Map<String, dynamic>>> script;
  final sent = <int>[];
  FakeModel(this.s, this.script);
  Future<Map<String, dynamic>> call() async {
    expectValidHistory(s.contents);
    sent.add(s.contents.length);
    if (script.isEmpty) throw StateError('the script ran out');
    return {'role': 'model', 'parts': script.removeAt(0)};
  }
}

void main() {
  final au = load('au-withdrawal-slip');
  Session fresh() => Session([au]);
  void person(Session s, String text) => s.contents.add({'role': 'user', 'parts': [{'text': prepareUserMessage(s, text)}]});

  test('a tool that throws still gets an answer, and the next turn works', () async {
    final s = fresh();
    final ui = FakeUi()..keypadThrows = true;
    person(s, 'AU bank se paise nikalne hain');
    final m = FakeModel(s, [
      [say('Opening the form.'), call('open_form', {'form_id': 'au-withdrawal-slip'}), call('request_typing', {'field_id': 'bank_account'})],
      [say('Sorry, the keypad did not open. What is your name?')],
      [say('Thank you.')],
    ]);
    final t = await agentTurn(s, callModel: m.call, ui: ui);
    expect(ui.opened, ['bank_account']);
    expect(s.awaiting, isNull);
    expect(t.waiting, false);
    final answers = (s.contents[2]['parts'] as List).map((p) => (p as Map)['functionResponse'] as Map).toList();
    expect(answers.length, 2);
    expect((answers[1]['response'] as Map).containsKey('error'), true);
    person(s, 'Ramesh Kumar');
    await agentTurn(s, callModel: m.call, ui: ui);
    expectValidHistory(s.contents);
  });

  test('a call left without an answer is closed before the next request', () {
    final contents = <Map<String, dynamic>>[
      {'role': 'user', 'parts': [{'text': 'hello'}]},
      {'role': 'model', 'parts': [call('open_form', {'form_id': 'x'}), call('set_fields', {'fields': []})]},
      {'role': 'user', 'parts': [{'functionResponse': {'name': 'open_form', 'response': {'ok': true}}}, {'text': 'and again'}]},
      {'role': 'model', 'parts': [call('show_review')]},
    ];
    closeDanglingCalls(contents);
    expectValidHistory(contents);
    expect(contents.length, 5);
    expect(((contents[2]['parts'] as List)[2] as Map)['text'], 'and again');
  });

  test('a 100-entry chat is trimmed under the server limit without splitting a call from its answer', () async {
    final s = fresh();
    while (s.contents.length < 100) {
      s.contents.add({'role': 'user', 'parts': [{'text': 'message ${s.contents.length}'}]});
      s.contents.add({'role': 'model', 'parts': [say('ok'), call('set_fields', {'fields': []})]});
      s.contents.add({'role': 'user', 'parts': [{'functionResponse': {'name': 'set_fields', 'response': {'results': []}}}]});
      s.contents.add({'role': 'model', 'parts': [say('next?')]});
    }
    person(s, 'last message');
    final m = FakeModel(s, [[say('Got it.')]]);
    await agentTurn(s, callModel: m.call, ui: FakeUi());
    expect(m.sent.first <= 40, true, reason: 'sent ${m.sent.first}');
    expect(((s.contents.first['parts'] as List).first as Map)['text'], trimNote);
    expect(jsonEncode(s.contents).length < 60000, true);
    expect(jsonEncode(s.contents).contains('last message'), true);
    expectValidHistory(s.contents);
  });

  test('a long scripted chat never reaches the server limit', () async {
    final s = fresh();
    for (var i = 0; i < 60; i++) {
      person(s, 'answer $i');
      final m = FakeModel(s, [[say('ok'), call('clear_field', {'field_id': 'branch'})], [say('next?')]]);
      await agentTurn(s, callModel: m.call, ui: FakeUi());
      expect(m.sent.every((n) => n <= 42), true, reason: 'sent ${m.sent}');
    }
    expectValidHistory(s.contents);
  });

  test("the keypad opens from the tool call, and the fixed rule ignores the model's words", () async {
    final s = fresh();
    final ui = FakeUi();
    person(s, 'AU bank withdrawal');
    final m = FakeModel(s, [[say('Please type your account number.'), call('open_form', {'form_id': 'au-withdrawal-slip'}), call('request_typing', {'field_id': 'bank_account'})]]);
    final t = await agentTurn(s, callModel: m.call, ui: ui);
    expect(t.waiting, true);
    expect(ui.opened, ['bank_account']);
    expect(nextTypedField(s), isNull);

    final s2 = fresh();
    await execTool(s2, 'open_form', {'form_id': 'au-withdrawal-slip'}, ui);
    person(s2, 'hello');
    await agentTurn(s2, callModel: FakeModel(s2, [[say('Please type your account number.')]]).call, ui: ui);
    expect(nextTypedField(s2), isNull, reason: 'full_name comes first and is spoken');
    prepareUserMessage(s2, 'Ramesh Kumar');
    await execTool(s2, 'set_fields', {'fields': [{'field_id': 'full_name', 'value': 'Ramesh Kumar'}]}, ui);
    expect(nextTypedField(s2), isNull, reason: 'the branch is still to be asked aloud');
    for (final f in s2.form!.fields) { if (inputMethod(f) != 'type') s2.answers.putIfAbsent(f.id, () => 'X'); }
    expect(nextTypedField(s2)?.id, 'bank_account');
    s2.typingDeclined.add('bank_account');
    expect(nextTypedField(s2), isNull);
    s2.typingDeclined.clear();
    s2.unconfirmed.add('amount');
    expect(nextTypedField(s2), isNull);
  });

  test('a turn that runs out of rounds without speaking gets a line from the app', () async {
    final s = fresh();
    await execTool(s, 'open_form', {'form_id': 'au-withdrawal-slip'}, FakeUi());
    person(s, 'hmm');
    final m = FakeModel(s, List.generate(5, (_) => [call('clear_field', {'field_id': 'branch'})]));
    final t = await agentTurn(s, callModel: m.call, ui: FakeUi(), maxRounds: 5);
    expect(t.limit, true);
    expect(t.spoken, isEmpty);
    expectValidHistory(s.contents);
    final line = silentTurnLine(s);
    expect(line.key, 'askField');
    expect(line.field?.id, 'full_name');
    s.awaiting = const Awaiting('typing', ['bank_account']);
    expect(silentTurnLine(s).key, 'askType');
    expect(silentTurnLine(fresh()).key, 'sayAgain');
  });

  test('the fast path stops after one call only when every action worked', () async {
    final s = fresh();
    person(s, 'AU bank');
    final t = await agentTurn(s, callModel: FakeModel(s, [[say('Opened.'), call('open_form', {'form_id': 'au-withdrawal-slip'})], [say('second')]]).call, ui: FakeUi(), fastPath: true);
    expect(t.spoken, ['Opened.']);
    final s2 = fresh();
    person(s2, 'AU bank');
    final t2 = await agentTurn(s2, callModel: FakeModel(s2, [[say('Opened.'), call('open_form', {'form_id': 'nope'})], [say('Sorry, which form?')]]).call, ui: FakeUi(), fastPath: true);
    expect(t2.spoken, ['Opened.', 'Sorry, which form?']);
  });

  test('a name field whose id contains "account" is spoken, not an account number', () {
    FieldDef field(String id, String type) => FormDef.fromJson({
          'id': 'uploaded', 'title': {'en': 'Slip'},
          'fields': [{'id': id, 'type': type, 'label': {'en': id}, 'box': {'x': 0, 'y': 0, 'w': 1, 'h': 1}}],
        }).fields.first;
    final holder = field('name_of_the_account_holder', 'name');
    expect(inputMethod(holder), 'voice');
    final s = fresh();
    s.heard.add('mohamed Ashik');
    expect(checkValue(s, holder, 'mohamed Ashik').ok, true);
    expect(inputMethod(field('type_of_account', 'text')), 'voice');
    expect(inputMethod(field('account_no', 'number')), 'type');
    expect(inputMethod(field('savings_account_number', 'text')), 'type');
  });
  test('a Hindi form filled by talking in English: Hindi writing, Hindi amount words', () async {
    final s = fresh();
    await execTool(s, 'open_form', {'form_id': 'au-withdrawal-slip'}, FakeUi());
    await execTool(s, 'set_form_language', {'lang': 'hi'}, FakeUi());
    s.heard.add('My name is Ramesh Kumar, I want to withdraw 15000');
    final r = await execTool(s, 'set_fields', {'fields': [{'field_id': 'full_name', 'value': 'रमेश कुमार'}, {'field_id': 'amount', 'value': '15000'}]}, FakeUi());
    expect((r.response['results'] as List).map((x) => (x as Map)['status']).toList(), ['filled', 'filled']);
    expect(s.answers['amount_words'], 'पंद्रह हज़ार रुपये');
  });

  test('asking for the mobile number in words opens its keypad', () {
    final s = fresh();
    openFormIn(s, FormDef.fromJson({'id': 'x', 'title': {'en': 'x'}, 'fields': [
      {'id': 'address', 'type': 'text', 'label': {'en': 'Address'}}, {'id': 'mobile', 'type': 'phone', 'label': {'en': 'Mobile No.'}},
    ]}));
    expect(askedTypedField(s, 'What is your mobile number?')?.id, 'mobile');
    expect(askedTypedField(s, 'What is your address?'), isNull);
    expect(s.form!.fields.last.label.en, 'Mobile number');
  });
}
