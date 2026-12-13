import 'package:flutter/services.dart';

/// Gemini Nano (AICore) writing an English answer in Hindi, for when the person asks to fill the form in Hindi.
class NanoHindi {
  static const _channel = MethodChannel('filee/aicore');

  static const system = 'You write an answer for an Indian form in Hindi (Devanagari script). Names of people, places, '
      'streets and businesses are written by their sound. Ordinary words are translated. Numbers stay as they are. '
      'Examples: Priya Sharma -> प्रिया शर्मा; Indian -> भारतीय; Farmer -> किसान; 12 Gandhi Road -> 12 गांधी रोड; '
      'Near the old temple -> पुराने मंदिर के पास. Reply with only the Hindi.';

  /// The Hindi writing, or throws if AICore is not there.
  static Future<String> convert(String text) async {
    final out = await _channel.invokeMapMethod<String, Object?>('generate', {
      'stage': 'stable',
      'system': system,
      'user': text,
      'temperature': 0.0,
      'topK': 1,
      'maxTokens': 80,
    });
    return '${out?['text'] ?? ''}'.trim().split('\n').first.replaceAll(RegExp(r'^["“]|["”.।]$'), '').trim();
  }
}
