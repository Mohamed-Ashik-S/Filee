import 'package:filee_engine/filee_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

// Voice: listening uses AICore speech recognition (Gemini based, advanced mode) where the phone has it, because it
// measured better than the phone's recognizer on the same recordings (speech lab, bench/speech-oneplus15r.json:
// 17/20 against 15/20, Hinglish numbers right). If AICore fails mid-answer, the phone's on-device recognizer hears
// the same audio (SpeechBridge.kt). Phones without AICore use the phone's recognizer through speech_to_text.
// Speaking uses the phone's voices.

String _locale(Lang lang) => lang == Lang.hi ? 'hi-IN' : 'en-IN';

class Voice {
  final FlutterTts _tts = FlutterTts();
  final SpeechToText _stt = SpeechToText();
  bool? _sttReady;
  final _aicore = <Lang, bool>{}; // AICore speech ready for this language
  bool _aicoreListening = false;
  static const _speech = MethodChannel('filee/speech');

  /// True while the microphone is listening.
  final ValueNotifier<bool> listening = ValueNotifier(false);

  /// Words heard so far while listening (AICore only).
  final ValueNotifier<String> heard = ValueNotifier('');

  Voice() {
    _speech.setMethodCallHandler((call) async {
      if (call.method == 'partial') heard.value = '${call.arguments}';
    });
  }

  Future<bool> _aicoreReady(Lang lang) async {
    final known = _aicore[lang];
    if (known != null) return known;
    try {
      final r = await _speech.invokeMapMethod<String, Object?>('status', {'mode': 'advanced', 'locale': _locale(lang)});
      return _aicore[lang] = r?['status'] == 'available';
    } catch (_) {
      return _aicore[lang] = false; // no AICore speech here (or a test)
    }
  }

  Future<void> speak(String text, Lang lang) async {
    if (text.trim().isEmpty) return;
    try {
      await _tts.stop();
      await _tts.setLanguage(_locale(lang));
      await _tts.speak(text);
    } catch (e) {
      debugPrint('Text to speech failed: $e');
    }
  }

  Future<void> stopSpeaking() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }

  /// Listens once and calls [onHeard] with the final words. Returns false if speech recognition is not available.
  Future<bool> listen(Lang lang, void Function(String words) onHeard) async {
    _sttReady ??= await _stt.initialize(
      onStatus: (s) => listening.value = s == 'listening',
      onError: (e) => listening.value = false,
    );
    if (_sttReady != true) return false; // also asks for the microphone permission
    await stopSpeaking();
    if (await _aicoreReady(lang)) {
      _aicoreListening = true;
      heard.value = '';
      listening.value = true;
      try {
        final r = await _speech.invokeMapMethod<String, Object?>('listen', {'locale': _locale(lang)});
        final words = (r?['text'] as String? ?? '').trim();
        debugPrint('FILEE_VOICE ${r?['engine']} "$words" ${r?['ms']}ms audio=${r?['audioMs']}ms'
            '${r?['aicoreError'] != null ? ' aicoreError=${r?['aicoreError']}' : ''}');
        if (words.isNotEmpty) onHeard(words);
        return true;
      } on PlatformException catch (e) {
        debugPrint('FILEE_VOICE AICore listen failed: ${e.code} ${e.message}');
        if (e.code != 'unavailable') return true;
        _aicore[lang] = false; // fall through to the phone's recognizer
      } finally {
        _aicoreListening = false;
        listening.value = false;
        heard.value = '';
      }
    }
    await _stt.listen(
      listenOptions: SpeechListenOptions(
        localeId: lang == Lang.hi ? 'hi_IN' : 'en_IN',
        onDevice: true, // stay on the phone
        partialResults: false,
        listenMode: ListenMode.dictation,
      ),
      onResult: (r) {
        if (r.finalResult && r.recognizedWords.trim().isNotEmpty) onHeard(r.recognizedWords);
      },
    );
    return true;
  }

  Future<void> stopListening() async {
    if (_aicoreListening) {
      await _speech.invokeMethod('stopListen');
    } else {
      await _stt.stop();
    }
  }

  void dispose() {
    _tts.stop();
    _stt.cancel();
    listening.dispose();
    heard.dispose();
  }
}
