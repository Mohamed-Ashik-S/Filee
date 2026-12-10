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
      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();
    }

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
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();
    expect(state.session!.values()['bank_account'], '123456');

    await say('jaipur');
    await say('5 thousand');
    await tester.tap(find.text('Yes'));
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
    await tester.tap(find.text('हिंदी'));
    await tester.pumpAndSettle();
    expect(find.text('फ़ॉर्म लाइब्रेरी'), findsOneWidget);
  });
}
