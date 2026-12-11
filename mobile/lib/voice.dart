// Voice out and voice in.
// - Voice out: Google's AI voice through our server (natural), sentence by sentence; the next
//   sentence is fetched while the current one plays. Falls back to the phone's own voice.
//   Each sentence is fetched once and reused, to keep the cost down.
// - Voice in: Android speech recognition (backup). Wispr Flow needs no code: it types into the box.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:speech_to_text/speech_to_text.dart';
import 'api.dart';

class Voice {
  final FlutterTts _tts = FlutterTts();
  final SpeechToText _stt = SpeechToText();
  final AudioPlayer _player = AudioPlayer();
  final Map<String, Uint8List> _cache = {};
  bool _sttReady = false;
  int _token = 0;
  bool aiVoice = true;

  Future<void> init() async {
    await _tts.awaitSpeakCompletion(true);
    await _tts.setSpeechRate(0.47);
  }

  static String langOf(String text, String appLang) {
    if (RegExp('[ऀ-ॿ]').hasMatch(text)) return 'hi';
    return appLang == 'hi' && !RegExp('[a-zA-Z]{3,}').hasMatch(text) ? 'hi' : 'en';
  }

  /// Split into sentences (short pieces start playing sooner)
  static List<String> sentences(String text) => text
      .split(RegExp(r'(?<=[.!?।])\s+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  Future<Uint8List?> _fetch(String text, String lang) async {
    final key = '$lang|$text';
    if (_cache.containsKey(key)) return _cache[key];
    try {
      final r = await http
          .post(Uri.parse('$apiBase/api/tts'), headers: {'Content-Type': 'application/json'}, body: jsonEncode({'text': text, 'lang': lang}))
          .timeout(const Duration(seconds: 13));
      if (r.statusCode != 200 || r.bodyBytes.length < 100) return null;
      if (_cache.length > 200) _cache.clear();
      return _cache[key] = r.bodyBytes;
    } catch (_) {
      return null;
    }
  }

  Future<void> _playBytes(Uint8List bytes) async {
    final done = Completer<void>();
    final sub = _player.onPlayerComplete.listen((_) { if (!done.isCompleted) done.complete(); });
    await _player.play(BytesSource(bytes, mimeType: 'audio/wav'));
    await done.future.timeout(const Duration(seconds: 40), onTimeout: () {});
    await sub.cancel();
  }

  Future<void> _phoneVoice(String text, String lang) async {
    await _tts.setLanguage(lang == 'hi' ? 'hi-IN' : 'en-IN');
    await _tts.speak(text);
  }

  /// Speak lines one after another. A newer call (or stop) cancels older ones.
  Future<void> say(List<String> lines, String appLang, {void Function(bool speaking)? onState}) async {
    final token = ++_token;
    final parts = <(String, String)>[];
    for (final line in lines) {
      for (final s in sentences(line)) { parts.add((s, langOf(s, appLang))); }
    }
    if (parts.isEmpty) return;
    onState?.call(true);
    Future<Uint8List?>? next = aiVoice ? _fetch(parts[0].$1, parts[0].$2) : null;
    for (var i = 0; i < parts.length; i++) {
      if (token != _token) return;
      final (text, lang) = parts[i];
      final current = next;
      next = (aiVoice && i + 1 < parts.length) ? _fetch(parts[i + 1].$1, parts[i + 1].$2) : null; // fetch ahead
      final audio = current == null ? null : await current;
      if (token != _token) return;
      if (audio != null) {
        await _playBytes(audio);
      } else {
        await _phoneVoice(text, lang);
      }
    }
    if (token == _token) onState?.call(false);
  }

  Future<void> stop() async {
    _token++;
    await _player.stop();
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
