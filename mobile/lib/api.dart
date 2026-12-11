// Talks to our Node server, which holds the Gemini key (the key is never inside the app).
// Over USB, `adb reverse tcp:3000 tcp:3000` makes the phone's localhost:3000 reach the laptop.
import 'dart:convert';
import 'package:http/http.dart' as http;

const apiBase = String.fromEnvironment('API_BASE', defaultValue: 'http://localhost:3000');

class ApiError implements Exception {
  final String code, message;
  ApiError(this.code, this.message);
  @override
  String toString() => message;
}

class Api {
  final http.Client _client = http.Client();

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body, Duration timeout) async {
    http.Response res;
    try {
      res = await _client
          .post(Uri.parse('$apiBase$path'), headers: {'Content-Type': 'application/json'}, body: jsonEncode(body))
          .timeout(timeout);
    } catch (e) {
      throw ApiError('network', 'Could not reach the Fillyyy server ($apiBase). Is it running, and is the phone connected?');
    }
    Map<String, dynamic> j = {};
    try { j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>; } catch (_) {}
    if (res.statusCode != 200) throw ApiError('${j['error'] ?? res.statusCode}', '${j['message'] ?? j['error'] ?? 'error ${res.statusCode}'}');
    return j;
  }

  /// One model turn. Retries once quietly (the model is sometimes briefly busy).
  Future<Map<String, dynamic>> agent(Map<String, dynamic> body) async {
    try {
      return (await _post('/api/agent', body, const Duration(seconds: 32)))['content'] as Map<String, dynamic>;
    } on ApiError catch (e) {
      if (e.code == 'no_key' || e.code == 'bad_request') rethrow;
      return (await _post('/api/agent', body, const Duration(seconds: 32)))['content'] as Map<String, dynamic>;
    }
  }

  /// Read a photo of a blank form. Returns {mode, form?}
  Future<Map<String, dynamic>> extract(String dataUrl) => _post('/api/extract', {'image': dataUrl, 'mimeType': 'image/jpeg'}, const Duration(seconds: 45));
}
