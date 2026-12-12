// The key the person types into GitHub test builds: kept on the phone, cleaned, removable,
// and Google's "bad key" answers are told apart from other errors.
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:fillyyy/gemini.dart';
import 'package:fillyyy/key_store.dart';

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('fillyyy_key'));
  tearDown(() async => dir.delete(recursive: true));

  test('a saved key is read back, trimmed, and can be removed', () async {
    final store = KeyStore(dir: () async => dir);
    expect(await store.load(), '');
    await store.save('  test-key-0123456789abcdef \n');
    expect(await store.load(), 'test-key-0123456789abcdef');
    await store.clear();
    expect(await store.load(), '');
    await store.clear(); // removing twice is fine
  });

  test('only key-shaped text can be saved', () {
    expect(looksLikeKey(''), isFalse);
    expect(looksLikeKey('short'), isFalse);
    expect(looksLikeKey('has a space in the middle 0123'), isFalse);
    expect(looksLikeKey('  test-key-0123456789abcdef  '), isTrue);
  });

  test("Google's answers about a bad key are recognised", () {
    expect(isKeyRejection(400, {'error': {'message': 'API key not valid. Please pass a valid API key.', 'status': 'INVALID_ARGUMENT', 'details': [{'reason': 'API_KEY_INVALID'}]}}), isTrue);
    expect(isKeyRejection(403, {'error': {'message': 'Permission denied', 'status': 'PERMISSION_DENIED'}}), isTrue);
    expect(isKeyRejection(401, {}), isTrue);
    expect(isKeyRejection(400, {'error': {'message': 'Invalid JSON payload', 'status': 'INVALID_ARGUMENT'}}), isFalse);
    expect(isKeyRejection(429, {'error': {'message': 'Quota exceeded'}}), isFalse);
    expect(isKeyRejection(500, {}), isFalse);
  });

  test('builds without ASK_FOR_KEY never ask (laptop builds unchanged)', () {
    expect(askForKey, isFalse);
  });
}
