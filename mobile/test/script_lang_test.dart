// The reply's language, read from its letters, picks the voice (script_lang.dart, Voice.plan).
import 'package:flutter_test/flutter_test.dart';
import 'package:fillyyy/script_lang.dart';
import 'package:fillyyy/voice.dart';

void main() {
  group('dominantLocale', () {
    test('each Indian script gets its own voice', () {
      expect(dominantLocale('नमस्ते, आपका नाम क्या है?'), 'hi-IN');
      expect(dominantLocale('Hello, what is your name?'), 'en-IN');
      expect(dominantLocale('வணக்கம், உங்கள் பெயர் என்ன?'), 'ta-IN');
      expect(dominantLocale('నమస్కారం, మీ పేరు ఏమిటి?'), 'te-IN');
      expect(dominantLocale('ನಮಸ್ಕಾರ, ನಿಮ್ಮ ಹೆಸರೇನು?'), 'kn-IN');
      expect(dominantLocale('നമസ്കാരം, നിങ്ങളുടെ പേര് എന്താണ്?'), 'ml-IN');
      expect(dominantLocale('নমস্কার, আপনার নাম কী?'), 'bn-IN');
      expect(dominantLocale('નમસ્તે, તમારું નામ શું છે?'), 'gu-IN');
      expect(dominantLocale('ਸਤ ਸ੍ਰੀ ਅਕਾਲ, ਤੁਹਾਡਾ ਨਾਮ ਕੀ ਹੈ?'), 'pa-IN');
      expect(dominantLocale('ନମସ୍କାର, ଆପଣଙ୍କ ନାମ କଣ?'), 'or-IN');
    });

    test('Marathi shares Devanagari, so it gets the Hindi voice', () {
      expect(dominantLocale('तुमचे नाव काय आहे?'), 'hi-IN');
    });

    test('a borrowed English word does not change the language', () {
      expect(dominantLocale('कृपया अपना Aadhaar नंबर टाइप करें।'), 'hi-IN');
      expect(dominantLocale('आपका PIN code क्या है?'), 'hi-IN');
      expect(dominantLocale('உங்கள் Aadhaar எண்ணை type செய்யுங்கள்.'), 'ta-IN');
    });

    test('one Hindi word in an English reply keeps it English', () {
      expect(dominantLocale('Your name in Hindi is रमेश, is that right?'), 'en-IN');
    });

    test('digits and punctuation are ignored', () {
      expect(dominantLocale('560001, 12/03/1960.'), isNull);
      expect(dominantLocale('१२३४। ॥'), isNull);
      expect(dominantLocale(''), isNull);
      expect(dominantLocale('पिन 560001 1234567890'), 'hi-IN');
    });

    test('a tie goes to the Indian script', () {
      expect(dominantLocale('ab कख'), 'hi-IN');
    });
  });

  group('sentenceLocale', () {
    test('English letters inside an Indian-language reply keep its voice', () {
      expect(sentenceLocale('Ramesh Kumar.', 'hi-IN'), 'hi-IN');
      expect(sentenceLocale('Ramesh Kumar.', 'ta-IN'), 'ta-IN');
      expect(sentenceLocale('Ramesh Kumar.', 'en-IN'), 'en-IN');
    });

    test('a sentence with Indian letters always gets an Indian voice', () {
      expect(sentenceLocale('नाम: Ramesh Kumar.', 'en-IN'), 'hi-IN');
    });

    test('a number keeps the reply voice', () {
      expect(sentenceLocale('560001.', 'ta-IN'), 'ta-IN');
    });
  });

  group('Voice.plan', () {
    test('a Hindi reply is spoken in Hindi throughout, even with a name in English letters', () {
      final parts = Voice.plan(['आपका नाम क्या है? Ramesh Kumar.'], 'en');
      expect(parts.map((p) => p.$2), ['hi-IN', 'hi-IN']);
    });

    test('a Tamil reply gets the Tamil voice whatever the app language', () {
      expect(Voice.plan(['உங்கள் பெயர் என்ன?'], 'hi').single.$2, 'ta-IN');
    });

    test('a line with only a number keeps the language of the line before it', () {
      expect(Voice.plan(['Hello.', '12345'], 'hi').map((p) => p.$2), ['en-IN', 'en-IN']);
      expect(Voice.plan(['12345'], 'hi').single.$2, 'hi-IN');
    });

    test('lines in different languages each get their own voice', () {
      final parts = Voice.plan(['What is your name?', 'आपका नाम क्या है?'], 'en');
      expect(parts.map((p) => p.$2), ['en-IN', 'hi-IN']);
    });
  });

  test('Hindi and English keep the screen in step; other languages only the voice', () {
    expect(appLangFor('hi-IN'), 'hi');
    expect(appLangFor('en-IN'), 'en');
    expect(appLangFor('ta-IN'), isNull);
    expect(localeForAppLang('hi'), 'hi-IN');
    expect(localeForAppLang('en'), 'en-IN');
  });
}
