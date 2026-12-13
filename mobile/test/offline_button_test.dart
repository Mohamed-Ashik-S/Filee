import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fillyyy/offline_button.dart';

void main() {
  const channel = MethodChannel('fillyyy/keyboard');

  Future<List<String>> tap(WidgetTester tester, {required bool installed}) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return installed;
    });
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: OfflineButton(lang: 'en'))));
    await tester.tap(find.text('Offline'));
    await tester.pump();
    return calls;
  }

  testWidgets('opens the offline app', (tester) async {
    expect(await tap(tester, installed: true), ['openOffline']);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('says so when it is not installed', (tester) async {
    await tap(tester, installed: false);
    expect(find.text("The offline app isn't installed on this phone"), findsOneWidget);
  });
}
