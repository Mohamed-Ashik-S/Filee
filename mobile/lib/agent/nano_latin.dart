import 'package:flutter/services.dart';

/// Gemini Nano (AICore) writing a Devanagari name, place or address in English letters. Compared with the code
/// converter (`toLatin` in filee_engine) by the transliteration bench; used only if it measures better.
class NanoLatin {
  static const _channel = MethodChannel('filee/aicore');

  static const system = 'You write Indian names, places and addresses in English letters, spelled the way they are '
      'usually written in India on forms. English words written in Devanagari go back to the English word. '
      'Examples: पुणे -> Pune; हनुमान नगर -> Hanuman Nagar; स्टेशन रोड -> Station Road; रवि शंकर -> Ravi Shankar. '
      'Reply with only the spelling.';

  /// The English spelling, or throws if AICore is not there.
  static Future<String> convert(String text) async {
    final out = await _channel.invokeMapMethod<String, Object?>('generate', {
      'stage': 'stable',
      'system': system,
      'user': text,
      'temperature': 0.0,
      'topK': 1,
      'maxTokens': 30,
    });
    return '${out?['text'] ?? ''}'.trim().split('\n').first.replaceAll(RegExp(r'^["“]|["”.]$'), '').trim();
  }
}
