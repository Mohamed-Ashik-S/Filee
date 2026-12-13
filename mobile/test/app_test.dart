import 'package:filee/agent/form_agent.dart';
import 'package:filee/app_state.dart';
import 'package:filee/main.dart';
import 'package:filee/voice.dart';
import 'package:filee_engine/filee_engine.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

/// Records what the app would say instead of calling the phone's voice.
class FakeVoice extends Voice {
  final said = <String>[];
  @override
  Future<void> speak(String text, Lang lang) async => said.add(text);
  @override
  Future<void> stopSpeaking() async {}
}

/// Stands in for Gemini Nano: replies by matching the masked sentence, and records what the model was sent.
class FakeAgent implements FormAgent {
  final sent = <String>[];
  @override
  String get name => 'fake';
  @override
  Future<String> explain(FormSkill form, SkillField field, Lang lang) async => 'Write your ${field.label.en}.';

  @override
  Future<AgentReply> reply(AgentState state, MaskedText masked) async {
    final t = masked.text;
    sent.add(t);
    if (t.contains('weather')) return const AgentReply([], 'I can only help with this form.');
    if (t.contains('want to take out')) {
      return const AgentReply([AgentAction('set_field', 'full_name', 'Ramesh Kumar'), AgentAction('set_field', 'amount', '<NUM_1>')], '');
    }
    if (t.startsWith('change the amount to')) return const AgentReply([AgentAction('set_field', 'amount', '<NUM_1>')], '');
    if (t.startsWith('change')) return const AgentReply([], ''); // nothing to fill: code handles the change
    final asking = state.asking;
    return AgentReply([if (asking != null) AgentAction('set_field', asking, t)], '');
  }
}

void main() {
  testWidgets('fill the AU withdrawal slip by typing: numbers need a yes, the review makes it final', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    final state = FileeState();
    await tester.runAsync(state.load);
    final voice = FakeVoice();
    await tester.pumpWidget(FileeApp(state: state, voice: voice));
    await tester.pumpAndSettle();

    // Home: the library lists the forms from assets/forms
    expect(find.text('AU Bank Withdrawal Slip'), findsOneWidget);
    expect(state.forms.length, 4);

    Future<void> say(String text) async {
      await tester.enterText(find.byKey(const Key('answer')), text);
      await tester.tap(find.byKey(const Key('send')));
      await tester.pumpAndSettle();
    }

    await tester.ensureVisible(find.text('AU Bank Withdrawal Slip'));
    await tester.tap(find.text('AU Bank Withdrawal Slip'));
    await tester.pumpAndSettle();
    expect(find.text('Question 1 of 4'), findsOneWidget);
    expect(voice.said.last, state.session!.form.askable.first.question.en);

    await say('ramesh kumar');
    expect(find.text('Question 2 of 4'), findsOneWidget);

    // A number is read back and not kept until "yes"
    await say('one two three four five six');
    expect(find.text('123456'), findsOneWidget);
    expect(state.session!.values()['bank_account'], isNull);
    await tester.tap(find.byKey(const Key('yes')));
    await tester.pumpAndSettle();
    expect(state.session!.values()['bank_account'], '123456');

    await say('jaipur');
    await say('5 thousand');
    await tester.tap(find.byKey(const Key('yes')));
    await tester.pumpAndSettle();

    // Review: worked-out values are there, nothing is final yet
    expect(find.text('Check your answers'), findsOneWidget);
    expect(find.text('FIVE THOUSAND RUPEES'), findsOneWidget);
    expect(state.session!.isFinished, isFalse);

    await tester.tap(find.text('All correct'));
    await tester.pumpAndSettle();
    expect(state.session!.isFinished, isTrue);
    expect(find.text('Copy these onto the paper form'), findsOneWidget);
    expect(find.textContaining('Sign here'), findsOneWidget);
  });

  testWidgets('Hindi: the home screen and questions switch language', (tester) async {
    final state = FileeState();
    await tester.runAsync(state.load);
    await tester.pumpWidget(FileeApp(state: state, voice: FakeVoice()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('हिन्दी'));
    await tester.pumpAndSettle();
    expect(find.text('फ़ॉर्म लाइब्रेरी'), findsOneWidget);
  });

  testWidgets('with the on-device agent: one sentence fills two fields, the number still needs a yes, and it never sees digits', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    final agent = FakeAgent();
    final state = FileeState(agent: agent);
    await tester.runAsync(state.load);
    final voice = FakeVoice();
    await tester.pumpWidget(FileeApp(state: state, voice: voice));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('AU Bank Withdrawal Slip'));
    await tester.tap(find.text('AU Bank Withdrawal Slip'));
    await tester.pumpAndSettle();
    expect(find.text('AI'), findsOneWidget);

    Future<void> say(String text) async {
      await tester.enterText(find.byKey(const Key('answer')), text);
      await tester.tap(find.byKey(const Key('send')));
      await tester.pumpAndSettle();
    }

    // Off-topic: nothing changes, the agent's line is spoken before the question again
    await say('what is the weather today?');
    expect(find.byKey(const Key('agent-said')), findsOneWidget);
    expect(voice.said.last, startsWith('I can only help with this form.'));
    expect(find.text('Question 1 of 4'), findsOneWidget);

    await say('my name is Ramesh Kumar and I want to take out 5000');
    expect(agent.sent.last, 'my name is Ramesh Kumar and I want to take out <NUM_1>');
    expect(state.session!.values()['full_name'], 'RAMESH KUMAR');
    expect(state.session!.values()['amount'], isNull, reason: 'a number is kept only after yes');
    expect(find.text('5000'), findsOneWidget);
    await tester.tap(find.byKey(const Key('yes')));
    await tester.pumpAndSettle();
    expect(state.session!.values()['amount'], '5000');
    expect(find.text('Question 2 of 4'), findsOneWidget, reason: 'next open question: the account number');
  });

  testWidgets('with the agent, at the review: "change the amount to 3000" and "change the amount" both work', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    final state = FileeState(agent: FakeAgent());
    await tester.runAsync(state.load);
    await tester.pumpWidget(FileeApp(state: state, voice: FakeVoice()));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('AU Bank Withdrawal Slip'));
    await tester.tap(find.text('AU Bank Withdrawal Slip'));
    await tester.pumpAndSettle();

    Future<void> say(String text) async {
      await tester.enterText(find.byKey(const Key('answer')), text);
      await tester.tap(find.byKey(const Key('send')));
      await tester.pumpAndSettle();
    }

    Future<void> yes() async {
      await tester.tap(find.byKey(const Key('yes')));
      await tester.pumpAndSettle();
    }

    await say('Ramesh Kumar');
    await say('123456');
    await yes();
    await say('Jaipur');
    await say('5000');
    await yes();
    expect(find.text('Check your answers'), findsOneWidget);

    // With the new value: read back, yes, back to the review with the new amount
    await say('change the amount to 3000');
    expect(find.text('3000'), findsOneWidget);
    await yes();
    expect(find.text('Check your answers'), findsOneWidget);
    expect(state.session!.values()['amount'], '3000');

    // Without a value: the amount question opens, the answer goes back to the review
    await say('change the amount');
    expect(find.text(state.session!.form.askable.firstWhere((f) => f.id == 'amount').question.en), findsOneWidget);
    await say('2500');
    await yes();
    expect(find.text('Check your answers'), findsOneWidget);
    expect(state.session!.values()['amount'], '2500');
    expect(state.session!.isFinished, isFalse);
  });
}
