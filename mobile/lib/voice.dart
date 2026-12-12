// Voice out and voice in.
// - Voice out: Google's AI voice through our server (natural), sentence by sentence; the next
//   sentence is fetched while the current one plays. Falls back to the phone's own voice.
//   Each sentence is fetched once and reused, to keep the cost down.
// - Voice in: Android speech recognition (backup). Wispr Flow needs no code: it types into the box.
// - Language: each reply is spoken in the language of its letters (script_lang.dart), so a reply
//   in Tamil gets the Tamil voice. If the phone has no voice for it, the AI voice reads it (when
//   a key is set), else the English voice, and the screen is told once so it can say so.
import 'dart:async';
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'api.dart';
import 'say.dart';
import 'script_lang.dart';

class Voice {
  final FlutterTts _tts = FlutterTts();
  final SpeechToText _stt = SpeechToText();
  final AudioPlayer _player = AudioPlayer();
  final Api _api = Api();
  final Map<String, Uint8List> _cache = {};
  bool _sttReady = false;
  int _token = 0;
  bool aiVoice = false; // phone voice by default: instant and free; the AI voice is a switch
  final Map<String, Map<String, String>> _best = {}; // voice locale -> the phone's best voice for it
  final Set<String> _missing = {}; // voice locales this phone can't speak
  /// Told once per language when the phone has no voice for it
  void Function(String locale)? onMissingVoice;

  Future<void> init() async {
    await _tts.awaitSpeakCompletion(true);
    await _tts.setSpeechRate(0.5);
    // Pick the most natural voice the phone has: Google's "network" voices sound far better
    try {
      final voices = ((await _tts.getVoices) as List).cast<Map>();
      String norm(Map v) => '${v['locale']}'.toLowerCase().replaceAll('_', '-');
      for (final locale in localeNames.keys) {
        final code = locale.substring(0, 2);
        // Prefer the Indian voice (ta-IN); else the same language from elsewhere (ta-LK)
        var mine = voices.where((v) => norm(v) == locale.toLowerCase()).toList();
        if (mine.isEmpty) mine = voices.where((v) => norm(v).startsWith('$code-') || norm(v) == code).toList();
        int score(Map v) {
          final n = '${v['name']}'.toLowerCase();
          return (n.contains('network') ? 4 : 0) + ('${v['quality']}'.contains('high') || '${v['quality']}' == '400' ? 2 : 0) + (n.contains('local') ? 1 : 0);
        }
        mine.sort((a, b) => score(b) - score(a));
        if (mine.isNotEmpty) _best[locale] = {'name': '${mine.first['name']}', 'locale': '${mine.first['locale']}'};
      }
    } catch (_) {}
    // ignore: avoid_print
    print('Fillyyy voices: $_best');
  }

  String voiceFor(String lang) => _best[localeForAppLang(lang)]?['name'] ?? 'default';

  /// Each sentence with the voice locale to speak it in. A reply's language comes from its own
  /// letters; a line with no letters (only a number) keeps the language of the line before it,
  /// or the app's language.
  static List<(String, String)> plan(List<String> lines, String appLang) {
    final parts = <(String, String)>[];
    var previous = localeForAppLang(appLang);
    for (final line in lines) {
      final lineLocale = dominantLocale(line) ?? previous;
      previous = lineLocale;
      for (final s in sentences(line)) { parts.add((s, sentenceLocale(s, lineLocale))); }
    }
    return parts;
  }

  /// Split into sentences (short pieces start playing sooner)
  static List<String> sentences(String text) => text
      .split(RegExp(r'(?<=[.!?।])\s+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  Future<Uint8List?> _fetch(String text, String locale) async {
    final key = '$locale|$text';
    if (_cache.containsKey(key)) return _cache[key];
    final audio = await _api.speech(text, appLangFor(locale) ?? locale);
    if (audio == null) return null;
    if (_cache.length > 200) _cache.clear();
    return _cache[key] = audio;
  }

  Future<void> _playBytes(Uint8List bytes) async {
    final done = Completer<void>();
    final sub = _player.onPlayerComplete.listen((_) { if (!done.isCompleted) done.complete(); });
    await _player.play(BytesSource(bytes, mimeType: 'audio/wav'));
    await done.future.timeout(const Duration(seconds: 40), onTimeout: () {});
    await sub.cancel();
  }

  /// Whether the phone can speak this locale: it has a voice for it, or its speech engine says so.
  Future<bool> _canSpeak(String locale) async {
    if (locale == englishLocale || _best.containsKey(locale)) return true; // English always works, as before
    if (_missing.contains(locale)) return false;
    var ok = false;
    try { ok = (await _tts.isLanguageAvailable(locale)) == true; } catch (_) {}
    if (!ok) _missing.add(locale);
    return ok;
  }

  /// Speak with the phone's own voice. Returns false when the phone has no voice for this locale.
  Future<bool> _phoneVoice(String text, String locale) async {
    if (!await _canSpeak(locale)) return false;
    try {
      final best = _best[locale];
      final set = await _tts.setLanguage(best?['locale'] ?? locale);
      if (best == null && locale != englishLocale && set != 1 && set != true) { _missing.add(locale); return false; }
      if (best != null) await _tts.setVoice(best);
      await _tts.speak(text);
      return true;
    } catch (_) {
      _missing.add(locale);
      return false;
    }
  }

  /// When the phone has no voice for a language: the AI voice (it speaks every language), and if
  /// that isn't available, the English voice, so the app never goes quiet.
  Future<void> _fallback(String text, String locale, int token) async {
    if (!_toldMissing.contains(locale)) { _toldMissing.add(locale); onMissingVoice?.call(locale); }
    final audio = _aiFallbackFailed ? null : await _fetch(text, locale);
    if (token != _token) return;
    if (audio != null) { await _playBytes(audio); return; }
    _aiFallbackFailed = true; // don't wait for the AI voice again on every sentence
    await _phoneVoice(text, englishLocale);
  }
  final Set<String> _toldMissing = {};
  bool _aiFallbackFailed = false;

  /// Speak lines one after another. A newer call (or stop) cancels older ones.
  Future<void> say(List<String> lines, String appLang, {void Function(bool speaking)? onState}) async {
    final token = ++_token;
    final parts = plan(lines.map(speakable).toList(), appLang);
    if (parts.isEmpty) return;
    onState?.call(true);
    Future<Uint8List?>? next = aiVoice ? _fetch(parts[0].$1, parts[0].$2) : null;
    for (var i = 0; i < parts.length; i++) {
      if (token != _token) return;
      final (text, locale) = parts[i];
      final current = next;
      next = (aiVoice && i + 1 < parts.length) ? _fetch(parts[i + 1].$1, parts[i + 1].$2) : null; // fetch ahead
      final audio = current == null ? null : await current;
      if (token != _token) return;
      if (audio != null) {
        await _playBytes(audio);
      } else if (!await _phoneVoice(text, locale)) {
        await _fallback(text, locale, token);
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
  /// [locale] is a voice locale like ta-IN: the person is heard in the language of the last reply.
  Future<bool> listen(String locale, {required void Function(String text, bool done) onResult, required void Function() onEnd}) async {
    if (!_sttReady) {
      _sttReady = await _stt.initialize(onStatus: (s) { if (s == 'done' || s == 'notListening') onEnd(); }, onError: (_) => onEnd());
      if (!_sttReady) return false;
    }
    await _stt.listen(
      // ignore: deprecated_member_use
      localeId: locale.replaceAll('-', '_'),
      onResult: (r) => onResult(r.recognizedWords, r.finalResult),
      listenOptions: SpeechListenOptions(partialResults: true, listenMode: ListenMode.dictation),
      // ignore: deprecated_member_use
      pauseFor: const Duration(seconds: 3),
    );
    return true;
  }

  Future<void> stopListening() => _stt.stop();
}
