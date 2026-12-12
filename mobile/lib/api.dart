// The app's connection to the AI.
// - Built with a key (--dart-define-from-file=../.env): the phone calls Google directly, so it
//   works anywhere with internet, without the laptop.
// - Built without a key: it uses our Node server (which holds the key), for development over USB.
// - Built on GitHub (ASK_FOR_KEY=true, no key inside): the person types their own key into the app
//   once; it is kept on the phone and the phone calls Google directly, like the laptop build.
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'gemini.dart';
import 'key_store.dart';

const builtInKey = String.fromEnvironment('GEMINI_API_KEY');
const apiBase = String.fromEnvironment('API_BASE', defaultValue: 'http://localhost:3000');

class ApiError implements Exception {
  final String code, message;
  ApiError(this.code, this.message);
  @override
  String toString() => message;
}

class Api {
  final http.Client _client = http.Client();
  GeminiDirect? _direct;

  // The key typed into the app, shared by every Api on this phone (screen and voice).
  static String _typedKey = '';
  static final KeyStore _store = KeyStore();
  static String get _key => builtInKey.isNotEmpty ? builtInKey : _typedKey;

  bool get direct => _key.isNotEmpty;
  /// This build lets the person type in their own key.
  static bool get canChangeKey => askForKey && builtInKey.isEmpty;
  /// The person still has to type their key before anything works.
  static bool get needsKey => canChangeKey && _typedKey.isEmpty;

  static Future<void> loadKey() async { if (canChangeKey) _typedKey = await _store.load(); }
  static Future<void> saveKey(String key) async { await _store.save(key); _typedKey = cleanKey(key); }
  static Future<void> clearKey() async { await _store.clear(); _typedKey = ''; }

  Future<GeminiDirect> _gemini() async {
    if (_direct?.key != _key) _direct = GeminiDirect(_key, jsonDecode(await rootBundle.loadString('assets/agent/config.json')) as Map<String, dynamic>);
    return _direct!;
  }

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body, Duration timeout) async {
    http.Response res;
    try {
      res = await _client
          .post(Uri.parse('$apiBase$path'), headers: {'Content-Type': 'application/json'}, body: jsonEncode(body))
          .timeout(timeout);
    } catch (e) {
      throw ApiError('network', 'Could not reach the Filly server ($apiBase). Is it running, and is the phone connected?');
    }
    Map<String, dynamic> j = {};
    try { j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>; } catch (_) {}
    if (res.statusCode != 200) throw ApiError('${j['error'] ?? res.statusCode}', '${j['message'] ?? j['error'] ?? 'error ${res.statusCode}'}');
    return j;
  }

  Future<Map<String, dynamic>> _agentOnce(Map<String, dynamic> body) async {
    if (!direct) return (await _post('/api/agent', body, const Duration(seconds: 32)))['content'] as Map<String, dynamic>;
    try {
      return await (await _gemini()).agent(body);
    } on GeminiError catch (e) {
      throw ApiError(e.badKey ? 'bad_key' : e.status == 400 || e.status == 403 ? 'bad_request' : 'model', e.message);
    }
  }

  /// One model turn. Retries once quietly (the model is sometimes briefly busy).
  Future<Map<String, dynamic>> agent(Map<String, dynamic> body) async {
    try {
      return await _agentOnce(body);
    } on ApiError catch (e) {
      if (e.code == 'no_key' || e.code == 'bad_request' || e.code == 'bad_key') rethrow;
      return _agentOnce(body);
    }
  }

  /// Read a photo of a blank form. Returns {mode, form?}
  Future<Map<String, dynamic>> extract(Uint8List jpeg) async {
    if (!direct) {
      return _post('/api/extract', {'image': 'data:image/jpeg;base64,${base64Encode(jpeg)}', 'mimeType': 'image/jpeg'}, const Duration(seconds: 45));
    }
    try {
      return {'mode': 'real', 'form': await (await _gemini()).readForm(jpeg)};
    } on GeminiError catch (e) {
      if (e.badKey) throw ApiError('bad_key', e.message);
      rethrow;
    }
  }

  /// Web links for a blank form; empty when the search is not possible (the screen still offers Google)
  Future<List<({String title, String url})>> searchForm(String name) async {
    if (!direct) return const [];
    try {
      return await (await _gemini()).searchForm(name);
    } catch (_) {
      return const [];
    }
  }

  /// Natural AI voice as WAV bytes, or null (the app then uses the phone's voice)
  Future<Uint8List?> speech(String text, String lang) async {
    if (direct) return (await _gemini()).speech(text);
    try {
      final r = await _client
          .post(Uri.parse('$apiBase/api/tts'), headers: {'Content-Type': 'application/json'}, body: jsonEncode({'text': text, 'lang': lang}))
          .timeout(const Duration(seconds: 13));
      return r.statusCode == 200 && r.bodyBytes.length > 100 ? r.bodyBytes : null;
    } catch (_) {
      return null;
    }
  }
}
