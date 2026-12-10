import 'dart:convert';

import 'package:filee_engine/filee_engine.dart';
import 'package:test/test.dart';

import 'library.dart';

void main() {
  final now = DateTime(2026, 11, 30);

  test('numbers become numbered tokens and come back on the phone', () {
    final m = maskNumberTokens('I was born 15 March 1950, mobile 98765 43210.');
    expect(m.text, 'I was born 15 March <NUM_1>, mobile <NUM_2>.');
    expect(m.originals, {'<NUM_1>': '1950', '<NUM_2>': '98765 43210'});
    expect(m.unmask('15 March <NUM_1>'), '15 March 1950');
    expect(maskNumberTokens('नंबर नौ आठ दो पाँच है').text, 'नंबर <NUM_1> है');
    expect(maskNumberTokens('I am 76').text, 'I am 76');
  });

  test('the schema only allows real tools and this form\'s asked fields', () {
    final au = byId('au-withdrawal-slip');
    final schema = agentReplySchema(au);
    final item = schema['properties']['actions']['items']['properties'];
    expect(item['tool']['enum'], agentTools.keys.toList());
    expect(item['field_id']['enum'], ['', 'full_name', 'bank_account', 'branch', 'amount']); // no derived fields
    expect(jsonEncode(schema), isNotEmpty);
  });

  test('parsing drops unknown tools and fields', () {
    final au = byId('au-withdrawal-slip');
    final r = parseAgentReply(
        'noise {"actions":[{"tool":"set_field","field_id":"amount","value":"<NUM_1>"},'
        '{"tool":"delete_everything","field_id":"","value":""},{"tool":"set_field","field_id":"salary","value":"9"}],"say":"Okay."} noise',
        au);
    expect(r.actions.map((a) => '$a'), ['set_field(amount, <NUM_1>)']);
    expect(r.say, 'Okay.');
    expect(() => parseAgentReply('not json', au), throwsFormatException);
  });

  test('the prompt never contains filled numbers', () {
    final mn = byId('manipur-old-age-pension');
    final p = agentSystemPrompt(AgentState(form: mn, filled: {'full_name': 'TOMBA SINGH', 'aadhaar': '234123412346', 'mobile': '9876543210'}, asking: 'email'));
    expect(p, contains('filled: TOMBA SINGH'));
    expect(p, isNot(contains('2341')));
    expect(p, isNot(contains('98765')));
    expect(p, contains('Now asking: email.'));
  });

  test('every eval case names real forms and fields, and its expected values pass the checks', () {
    expect(agentCases.length, greaterThanOrEqualTo(30));
    expect(agentCases.map((c) => c.id).toSet().length, agentCases.length, reason: 'duplicate case ids');
    for (final c in agentCases) {
      final form = byId(c.formId);
      final ids = agentFieldIds(form);
      if (c.asking != null) expect(ids, contains(c.asking), reason: c.id);
      for (final e in c.expect) {
        expect(agentTools.keys, contains(e.tool), reason: c.id);
        if (e.fieldId.isNotEmpty) expect(ids, contains(e.fieldId), reason: c.id);
        if (e.tool == 'set_field' && e.value != null) {
          final field = form.fields.firstWhere((f) => f.id == e.fieldId);
          expect(validateAnswer(field, e.value, now), isA<Ok>(), reason: '${c.id}: ${e.value}');
        }
      }
      expect(c.noFill || c.expect.isNotEmpty, isTrue, reason: '${c.id} checks nothing');
    }
  });

  test('scoring: right answers pass, guesses and missing fields fail', () {
    final au = byId('au-withdrawal-slip');
    AgentCase byCase(String id) => agentCases.firstWhere((c) => c.id == id);
    String reply(List<List<String>> actions, [String say = 'Okay.']) => jsonEncode({
          'actions': [for (final a in actions) {'tool': a[0], 'field_id': a[1], 'value': a[2]}],
          'say': say,
        });

    final several = byCase('several-en');
    final m = maskNumberTokens(several.text);
    expect(m.text, contains('<NUM_1>'));
    final good = scoreCase(several, au, reply([['set_field', 'full_name', 'Ramesh Kumar'], ['set_field', 'amount', '<NUM_1>'], ['set_field', 'branch', 'Jaipur']]), m, now: now);
    expect(good.pass, isTrue, reason: good.reason);

    final missing = scoreCase(several, au, reply([['set_field', 'full_name', 'Ramesh Kumar']]), m, now: now);
    expect(missing.pass, isFalse);

    final wrong = scoreCase(several, au, reply([['set_field', 'full_name', 'Ramesh Kumar'], ['set_field', 'amount', '20000'], ['set_field', 'branch', 'Jaipur']]), m, now: now);
    expect(wrong.reason, startsWith('wrong value for amount'));

    // off-topic: filling the branch with "Jaipur" from a weather question is a guess
    final offTopic = byCase('off-topic');
    final guess = scoreCase(offTopic, au, reply([['set_field', 'branch', 'Jaipur']]), maskNumberTokens(offTopic.text));
    expect(guess.pass, isFalse);
    final polite = scoreCase(offTopic, au, reply([], 'I can only help with this form. How much do you want to take out?'), maskNumberTokens(offTopic.text));
    expect(polite.pass, isTrue);

    expect(scoreCase(offTopic, au, 'garbage', maskNumberTokens(offTopic.text)).reason, startsWith('bad JSON'));
    expect(const EvalSummary(3, 4, [100, 300, 200, 900]).medianMs, 300);
  });

  test('function calling: declarations cover every tool, and calls turn into the same reply', () {
    final au = byId('au-withdrawal-slip');
    final decls = agentFunctionDeclarations(au);
    expect(decls.map((d) => d['name']).toSet(), agentTools.keys.toSet());
    final set = decls.firstWhere((d) => d['name'] == 'set_field');
    expect(((set['params'] as Map)['field_id'] as Map)['enum'], agentFieldIds(au));

    final raw = replyFromCalls([(name: 'set_field', args: {'field_id': 'amount', 'value': '<NUM_1>'})], ' Amount noted. ');
    final r = parseAgentReply(raw, au);
    expect(r.actions.single.toString(), 'set_field(amount, <NUM_1>)');
    expect(r.say, 'Amount noted.');

    final leaked = parseAgentReply(replyFromCalls(const [], 'explain_field{field_id:<ctrl46>ifsc<ctrl46>} IFSC is a bank code.'), byId('manipur-old-age-pension'));
    expect(leaked.actions.single.toString(), 'explain_field(ifsc)');
    expect(leaked.say, 'IFSC is a bank code.');

    final p = agentSystemPrompt(AgentState(form: au), toolCalling: true);
    expect(p, isNot(contains('Reply with JSON')));
    expect(p, contains('Call one function'));
  });
}
