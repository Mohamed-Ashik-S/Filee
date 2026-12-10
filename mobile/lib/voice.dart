import 'package:filee_engine/filee_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

// Voice for the Basic tier: the phone's own speech services, asked to stay on the phone. The Phase 2 models
// (sherpa-onnx speech to text and voices, plan 5.4 and 5.6) will replace these; the phone's voices stay as fallback.

String _locale(Lang lang) => lang == Lang.hi ? 'hi-IN' : 'en-IN';

class Voice {
  final FlutterTts _tts = FlutterTts();
  final SpeechToText _stt = SpeechToText();
  bool? _sttReady;

  /// True while the microphone is listening.
  final ValueNotifier<bool> listening = ValueNotifier(false);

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
    if (_sttReady != true) return false;
    await stopSpeaking();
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

  Future<void> stopListening() => _stt.stop();

  void dispose() {
    _tts.stop();
    _stt.cancel();
    listening.dispose();
  }
}
