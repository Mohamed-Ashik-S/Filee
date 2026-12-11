// Voice out (Android text-to-speech) and voice in (Android speech recognition).
// Wispr Flow needs no code: it types into the focused text box like a keyboard.
import 'dart:async';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

class Voice {
  final FlutterTts _tts = FlutterTts();
  final SpeechToText _stt = SpeechToText();
  bool _sttReady = false;
  int _token = 0;

  Future<void> init() async {
    await _tts.awaitSpeakCompletion(true);
    await _tts.setSpeechRate(0.47);
  }

  static String langOf(String text, String appLang) {
    if (RegExp('[ऀ-ॿ]').hasMatch(text)) return 'hi';
    return appLang == 'hi' && !RegExp('[a-zA-Z]{3,}').hasMatch(text) ? 'hi' : 'en';
  }

  /// Speak lines one after another. A newer call (or stop) cancels older ones.
  Future<void> say(List<String> lines, String appLang, {void Function(bool speaking)? onState}) async {
    final token = ++_token;
    for (final line in lines.where((l) => l.trim().isNotEmpty)) {
      if (token != _token) return;
      onState?.call(true);
      await _tts.setLanguage(langOf(line, appLang) == 'hi' ? 'hi-IN' : 'en-IN');
      await _tts.speak(line);
    }
    if (token == _token) onState?.call(false);
  }

  Future<void> stop() async {
    _token++;
    await _tts.stop();
  }

  bool get listening => _stt.isListening;

  /// Android's speech recognition (backup when Wispr Flow is not used)
  Future<bool> listen(String lang, {required void Function(String text, bool done) onResult, required void Function() onEnd}) async {
    if (!_sttReady) {
      _sttReady = await _stt.initialize(onStatus: (s) { if (s == 'done' || s == 'notListening') onEnd(); }, onError: (_) => onEnd());
      if (!_sttReady) return false;
    }
    await _stt.listen(
      // ignore: deprecated_member_use
      localeId: lang == 'hi' ? 'hi_IN' : 'en_IN',
      onResult: (r) => onResult(r.recognizedWords, r.finalResult),
      listenOptions: SpeechListenOptions(partialResults: true, listenMode: ListenMode.dictation),
      // ignore: deprecated_member_use
      pauseFor: const Duration(seconds: 3),
    );
    return true;
  }

  Future<void> stopListening() => _stt.stop();
}
