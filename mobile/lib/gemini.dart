// The phone talks to Google's Gemini directly, so it needs no laptop and no server.
// Port of lib/agent.js, lib/gemini.js and lib/tts.js. The instructions, tools and reader prompt
// are exported from those files into assets/agent/config.json (tools/export-mobile-agent.js).
//
// The API key is put into the app when it is built (--dart-define-from-file=../.env) and is never
// in the source code. Anyone who has the APK could dig it out, so do not share the APK; use a
// budget-capped key and replace it after the demo. A real product keeps the key on a server.
import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;

const _chatModel = 'gemini-3.5-flash-lite';
const _chatBackup = 'gemini-3.5-flash';
const _visionModel = 'gemini-3.8-flash';
const _visionBackup = 'gemini-3.5-flash-lite';
const _ttsModel = 'gemini-3.8-flash-lite-tts';
const _ttsVoice = 'Kore';

class GeminiError implements Exception {
  final String message;
  final int status;
  final bool badKey; // Google refused the API key itself
  GeminiError(this.message, [this.status = 0, this.badKey = false]);
  @override
  String toString() => message;
}

/// True when Google's error says the API key itself is wrong, missing or not allowed.
bool isKeyRejection(int status, Map<String, dynamic> body) {
  if (status == 401) return true;
  if (status != 400 && status != 403) return false;
  final err = body['error'];
  if (err is! Map) return status == 403;
  final text = '${err['message'] ?? ''} ${err['status'] ?? ''} ${jsonEncode(err['details'] ?? const [])}';
  return text.contains('API_KEY_INVALID') || text.contains('API key') || text.contains('API_KEY_') ||
      (status == 403 && text.contains('PERMISSION_DENIED'));
}

class GeminiDirect {
  final String key;
  final String instructions, readerPrompt;
  final List<dynamic> tools;
  final http.Client _client = http.Client();
  GeminiDirect(this.key, Map<String, dynamic> config)
      : instructions = config['instructions'] as String,
        readerPrompt = config['readerPrompt'] as String,
        tools = config['tools'] as List<dynamic>;

  Future<Map<String, dynamic>> _call(String model, Map<String, dynamic> payload, Duration timeout) async {
    http.Response res;
    try {
      res = await _client
          .post(Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent'),
              headers: {'Content-Type': 'application/json', 'x-goog-api-key': key}, body: jsonEncode(payload))
          .timeout(timeout);
    } catch (e) {
      throw GeminiError('No answer from Google. Check the internet connection.', 504);
    }
    Map<String, dynamic> body = {};
    try { body = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>; } catch (_) {}
    if (res.statusCode != 200) {
      final badKey = isKeyRejection(res.statusCode, body);
      final msg = badKey ? 'Google did not accept the API key.'
          : res.statusCode == 429 ? 'The assistant is busy.'
          : (res.statusCode == 400 || res.statusCode == 403) ? 'The API key or model was rejected.'
          : 'The assistant is not available right now.';
      throw GeminiError(msg, res.statusCode, badKey);
    }
    return body;
  }

  // ---------- instructions (same text as the web version) ----------
  static String describeForm(Map<String, dynamic>? skill) {
    if (skill == null || skill['fields'] is! List) return 'No form is open yet.';
    final lines = <String>['Open form: ${skill['title']} (id: ${skill['id']})${skill['uploaded'] == true ? ' - read from a photo, so field names may be imperfect' : ''}', 'Fields:'];
    for (final f in (skill['fields'] as List).cast<Map>()) {
      final bits = <String>['- ${f['id']}: "${f['label']}"', 'type ${f['type']}'];
      bits.add(f['auto'] == true ? 'FILLED AUTOMATICALLY, never ask' : 'input ${f['input']}');
      if (f['options'] != null) bits.add('options: ${(f['options'] as List).join(' / ')}');
      if (f['help'] != null) bits.add('help: ${f['help']}');
      lines.add(bits.join('; '));
    }
    lines.add(skill['writeIn'] == 'hi' ? 'Write the values on this form in: Hindi, in Devanagari script' : 'Write the values on this form in: English, in English letters');
    final bring = (skill['bring'] as List?) ?? const [];
    final hand = (skill['handSteps'] as List?) ?? const [];
    if (bring.isNotEmpty) lines.add('Things to keep ready: ${bring.join('; ')}');
    if (hand.isNotEmpty) lines.add('Done by hand afterwards: ${hand.join('; ')}');
    return lines.join('\n');
  }

  static String describeState(Map<String, dynamic>? state) {
    if (state == null) return 'Nothing filled yet.';
    String list(String k, String none) { final l = (state[k] as List?) ?? const []; return l.isEmpty ? none : l.join(', '); }
    final out = <String>['Filled: ${list('filled', 'none')}', 'Still empty: ${list('missing', 'none')}'];
    if (((state['skipped'] as List?) ?? const []).isNotEmpty) out.add('Left empty on purpose: ${list('skipped', '')}');
    if (state['awaiting'] != null) out.add('Waiting for: ${state['awaiting']}');
    if (((state['unconfirmed'] as List?) ?? const []).isNotEmpty) out.add('Spoken numbers not yet confirmed: ${list('unconfirmed', '')}');
    out.add('Review: ${state['review'] ?? 'not shown'}');
    return out.join('\n');
  }

  String buildInstructions(Map<String, dynamic> body) {
    final catalog = ((body['catalog'] as List?) ?? const []).cast<Map>();
    final library = catalog.isEmpty ? '- (empty)' : catalog.map((c) => '- ${c['id']}: ${c['title']}${(c['about'] ?? '').toString().isNotEmpty ? ' (${c['about']})' : ''}').join('\n');
    final values = {
      'lang': body['lang'] == 'hi' ? 'Hindi' : 'English',
      'library': library,
      'form': describeForm(body['skill'] as Map<String, dynamic>?),
      'state': describeState(body['state'] as Map<String, dynamic>?),
    };
    return instructions.replaceAllMapped(RegExp(r'\{\{(\w+)\}\}'), (m) => values[m[1]] ?? '');
  }

  /// One model turn: returns {role: 'model', parts: [...]}
  Future<Map<String, dynamic>> agent(Map<String, dynamic> body) async {
    final payload = {
      'systemInstruction': {'parts': [{'text': buildInstructions(body)}]},
      'tools': [{'functionDeclarations': tools}],
      'contents': body['contents'],
      'generationConfig': {'temperature': 0.4, 'maxOutputTokens': 1200, 'thinkingConfig': {'thinkingLevel': 'low'}},
    };
    Map<String, dynamic> res;
    try {
      res = await _call(_chatModel, payload, const Duration(seconds: 15));
    } on GeminiError catch (e) {
      if (![429, 500, 503, 504].contains(e.status)) rethrow;
      res = await _call(_chatBackup, payload, const Duration(seconds: 20));
    }
    final content = (res['candidates'] as List?)?.firstOrNull?['content'];
    final parts = content?['parts'] as List?;
    if (parts == null || parts.isEmpty) throw GeminiError('The assistant gave no answer.');
    return {'role': 'model', 'parts': parts};
  }

  // ---------- photo of a new form ----------
  Future<Map<String, dynamic>> readForm(Uint8List jpeg) async {
    Future<Map<String, dynamic>> once(String model, Map<String, dynamic>? thinking, Duration timeout) async {
      final res = await _call(model, {
        'contents': [{'parts': [{'text': readerPrompt}, {'inline_data': {'mime_type': 'image/jpeg', 'data': base64Encode(jpeg)}}]}],
        'generationConfig': {'responseMimeType': 'application/json', 'temperature': 0.1, 'maxOutputTokens': 12000, 'thinkingConfig': ?thinking},
      }, timeout);
      final parts = ((res['candidates'] as List?)?.firstOrNull?['content']?['parts'] as List?) ?? const [];
      final text = parts.map((p) => (p as Map)['text'] ?? '').join();
      if (text.isEmpty) throw GeminiError('the reader returned nothing');
      return cleanForm(parseJson(text));
    }
    try {
      return await once(_visionModel, {'thinkingLevel': 'medium'}, const Duration(seconds: 45));
    } catch (_) {
      return once(_visionBackup, null, const Duration(seconds: 25));
    }
  }

  // ---------- where to get a blank form ----------
  /// Web pages (title, https link) where the blank form may be downloaded, via Google Search
  Future<List<({String title, String url})>> searchForm(String name) async {
    final res = await _call(_chatModel, {
      'contents': [{'role': 'user', 'parts': [{'text': 'Find where to download the blank "$name" in India. Prefer the official website of the bank or government department. Answer in one short line.'}]}],
      'tools': [{'google_search': {}}],
    }, const Duration(seconds: 20));
    final chunks = (((res['candidates'] as List?)?.firstOrNull?['groundingMetadata'] as Map?)?['groundingChunks'] as List?) ?? const [];
    final found = <String, String>{};
    for (final c in chunks) {
      final web = (c as Map)['web'] as Map?;
      final url = '${web?['uri'] ?? ''}';
      if (url.startsWith('https://')) found.putIfAbsent('${web?['title'] ?? url}', () => url);
    }
    return [for (final e in found.entries.take(3)) (title: e.key, url: e.value)];
  }

  // ---------- natural AI voice ----------
  Future<Uint8List?> speech(String text) async {
    try {
      final res = await _call(_ttsModel, {
        'contents': [{'parts': [{'text': text}]}], // only the words to say: any instruction here gets read aloud
        'generationConfig': {'responseModalities': ['AUDIO'], 'speechConfig': {'voiceConfig': {'prebuiltVoiceConfig': {'voiceName': _ttsVoice}}}},
      }, const Duration(seconds: 12));
      final parts = ((res['candidates'] as List?)?.firstOrNull?['content']?['parts'] as List?) ?? const [];
      final part = parts.cast<Map>().where((p) => p['inlineData'] != null).firstOrNull;
      if (part == null) return null;
      final data = base64Decode(part['inlineData']['data'] as String);
      return '${part['inlineData']['mimeType']}'.toLowerCase().contains('wav') ? data : wav(data, 24000);
    } catch (_) {
      return null;
    }
  }
}

/// 16-bit mono PCM -> WAV file
Uint8List wav(Uint8List pcm, int rate) {
  final h = ByteData(44);
  void str(int at, String s) { for (var i = 0; i < s.length; i++) { h.setUint8(at + i, s.codeUnitAt(i)); } }
  str(0, 'RIFF'); h.setUint32(4, 36 + pcm.length, Endian.little); str(8, 'WAVE'); str(12, 'fmt ');
  h.setUint32(16, 16, Endian.little); h.setUint16(20, 1, Endian.little); h.setUint16(22, 1, Endian.little); h.setUint32(24, rate, Endian.little);
  h.setUint32(28, rate * 2, Endian.little); h.setUint16(32, 2, Endian.little); h.setUint16(34, 16, Endian.little); str(36, 'data'); h.setUint32(40, pcm.length, Endian.little);
  return Uint8List.fromList([...h.buffer.asUint8List(), ...pcm]);
}

// ---------- turning the reader's answer into a safe form ----------
const _types = ['text', 'name', 'date', 'number', 'phone', 'aadhaar', 'pincode', 'email', 'ifsc', 'choice'];

Map<String, dynamic> parseJson(String text) {
  final cleaned = text.trim().replaceFirst(RegExp(r'^```(?:json)?\s*', caseSensitive: false), '').replaceFirst(RegExp(r'\s*```$'), '');
  Map<String, dynamic> asMap(dynamic v) => v is List ? {'fields': v} : v as Map<String, dynamic>;
  try { return asMap(jsonDecode(cleaned)); } catch (_) {}
  final a = cleaned.indexOf('{');
  if (a < 0) throw GeminiError('the reader returned something that is not JSON');
  var depth = 0, lastFieldEnd = -1;
  var inStr = false, esc = false;
  for (var i = a; i < cleaned.length; i++) {
    final ch = cleaned[i];
    if (inStr) {
      if (esc) { esc = false; } else if (ch == r'\') { esc = true; } else if (ch == '"') { inStr = false; }
      continue;
    }
    if (ch == '"') {
      inStr = true;
    } else if (ch == '{' || ch == '[') {
      depth++;
    } else if (ch == '}' || ch == ']') {
      depth--;
      if (depth == 0) return asMap(jsonDecode(cleaned.substring(a, i + 1)));
      if (depth == 2 && ch == '}') lastFieldEnd = i;
    }
  }
  if (lastFieldEnd > 0) {
    try { return asMap(jsonDecode('${cleaned.substring(a, lastFieldEnd + 1)}]}')); } catch (_) {}
  }
  throw GeminiError('the reader returned something that is not JSON');
}

Map<String, double>? _toBox(Map item) {
  double n(dynamic v) => v is num ? v.toDouble() : (double.tryParse('$v') ?? double.nan);
  double x, y, w, h;
  final b2 = item['box_2d'];
  if (b2 is List && b2.length == 4) {
    final v = b2.map(n).toList(); // ymin, xmin, ymax, xmax on a 0..1000 scale
    x = v[1] / 1000; y = v[0] / 1000; w = (v[3] - v[1]) / 1000; h = (v[2] - v[0]) / 1000;
  } else if (item['box'] is Map) {
    final b = item['box'] as Map;
    x = n(b['x']); y = n(b['y']); w = n(b['w']); h = n(b['h']);
    if ([x, y, w, h].any((e) => e > 1)) { x /= 1000; y /= 1000; w /= 1000; h /= 1000; }
  } else {
    return null;
  }
  if (![x, y, w, h].every((e) => e.isFinite) || w <= 0 || h <= 0) return null;
  x = x.clamp(0.0, 1.0); y = y.clamp(0.0, 1.0);
  w = w > 1 - x ? 1 - x : w; h = h > 1 - y ? 1 - y : h;
  if (w < 0.01 || h < 0.003) return null;
  return {'x': x, 'y': y, 'w': w, 'h': h};
}

String _str(dynamic v, [String fallback = '']) => v is String && v.trim().isNotEmpty ? v.trim() : fallback;

/// Same rule as alignToLabel in lib/gemini.js: a blank to the right of its label is on the label's line
Map<String, double> alignToLabel(Map<String, double> box, Map<String, double>? label) {
  if (label == null) return box;
  if (box['x']! < label['x']! + label['w']! * 0.8 || box['h']! > label['h']! * 2.5) return box;
  final off = ((box['y']! + box['h']! / 2) - (label['y']! + label['h']! / 2)).abs();
  if (off <= label['h']! * 0.6 || off >= label['h']! * 3) return box;
  final y = label['y']! + label['h']! - box['h']!;
  return {...box, 'y': y < 0 ? 0 : y};
}

// Field skills (same rules as applyFieldSkills in lib/gemini.js): cash-count rows are dropped,
// today's date is filled, the amount in words follows the amount, age follows the date of birth.
final _skipLabel = RegExp(r'denomin|\bnotes?\b|\bcoins?\b|\bcount\b|\bpcs\b|pieces|for (bank|office) use|cashier|signature|नोट|सिक्के|हस्ताक्षर', caseSensitive: false);
final _numberOnlyLabel = RegExp(r'^\s*(₹|rs\.?)?\s*\d{1,4}\s*(x|×|\*)?\s*$', caseSensitive: false);
final _todayLabel = RegExp(r'date|दिनांक|तारीख|तिथि', caseSensitive: false);
final _notTodayLabel = RegExp(r'birth|dob|जन्म|issue|expir|valid|join|retire|marriage|death|from|till|since', caseSensitive: false);
final _wordsLabel = RegExp(r'words|शब्दों|pay to me|sum of|rupees.*only', caseSensitive: false);
final _amountLabel = RegExp(r'amount|rupees|\brs\b|₹|राशि|रुपये|total', caseSensitive: false);
final _ageLabel = RegExp(r'^\s*(age|आयु|उम्र)\b', caseSensitive: false);
final _dobLabel = RegExp(r'birth|dob|जन्म', caseSensitive: false);

List<Map<String, dynamic>> applyFieldSkills(List<Map<String, dynamic>> fields) {
  String en(Map f) => '${(f['label'] as Map)['en']}';
  final kept = fields.where((f) => !_skipLabel.hasMatch(en(f)) && !_numberOnlyLabel.hasMatch(en(f))).toList();
  final amount = kept.where((f) => f['type'] == 'number' && _amountLabel.hasMatch(en(f)) && !_wordsLabel.hasMatch(en(f))).firstOrNull;
  final dob = kept.where((f) => f['type'] == 'date' && _dobLabel.hasMatch(en(f))).firstOrNull;
  for (final f in kept) {
    if (f['type'] == 'date' && _todayLabel.hasMatch(en(f)) && !_notTodayLabel.hasMatch(en(f))) {
      f['derive'] = {'as': 'today'};
    } else if (amount != null && f != amount && f['type'] != 'number' && _wordsLabel.hasMatch(en(f))) {
      f['derive'] = {'from': amount['id'], 'as': 'words', 'bare': true, 'rupees': true};
    } else if (dob != null && f['type'] == 'number' && _ageLabel.hasMatch(en(f))) {
      f['derive'] = {'from': dob['id'], 'as': 'age'};
    }
  }
  return kept.isEmpty ? fields : kept;
}

Map<String, dynamic> cleanForm(Map<String, dynamic> raw) {
  final list = raw['fields'];
  if (list is! List || list.isEmpty) throw GeminiError('no fields were found in the photo');
  final used = <String>{};
  final fields = <Map<String, dynamic>>[];
  for (final item in list.take(40)) {
    if (item is! Map) continue;
    final en = _str(item['label_en']);
    if (en.isEmpty) continue;
    final hi = _str(item['label_hi'], en);
    final read = _toBox(item);
    if (read == null) continue;
    final type = _types.contains(item['type']) ? item['type'] as String : 'text';
    final box = type == 'choice' ? read : alignToLabel(read, _toBox({'box_2d': item['label_box_2d']}));
    var id = en.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_').replaceAll(RegExp(r'^_+|_+$'), '');
    if (id.length > 30) id = id.substring(0, 30);
    if (id.isEmpty) id = 'field_${fields.length + 1}';
    while (used.contains(id)) { id = '${id}_2'; }
    used.add(id);
    final f = <String, dynamic>{
      'id': id, 'type': type, 'label': {'en': en, 'hi': hi},
      'question': {'en': _str(item['question_en'], 'What is your ${en.toLowerCase()}?'), 'hi': _str(item['question_hi'], hi)},
      'box': box,
    };
    if (item['has_hint_text'] == true) f['hint'] = true;
    final cells = item['cells'];
    if (cells is int && cells >= 4 && cells <= 40) f['cells'] = cells;
    if (type == 'choice') {
      final rawOpts = (item['options'] as List?) ?? const [];
      final opts = <Map<String, dynamic>>[];
      final boxes = <String, dynamic>{};
      for (final o in rawOpts.take(12)) {
        final m = o is String ? <String, dynamic>{'en': o} : (o is Map ? o : <String, dynamic>{});
        final oen = _str(m['en']);
        if (oen.isEmpty) continue;
        final ohi = _str(m['hi'], oen);
        opts.add({'en': oen, 'hi': ohi, 'aliases': [oen.toLowerCase(), ohi]});
        final ob = _toBox(m);
        if (ob != null) boxes[oen] = ob;
      }
      if (opts.length < 2) {
        f['type'] = 'text';
      } else {
        f['options'] = opts;
        if (boxes.isNotEmpty) f['optionBoxes'] = boxes;
      }
    }
    fields.add(f);
  }
  if (fields.isEmpty) throw GeminiError('no usable fields were found in the photo');
  final title = _str(raw['title_en'], 'Uploaded form');
  return {'id': 'uploaded', 'language': raw['form_language'] == 'hi' ? 'hi' : 'en', 'title': {'en': title, 'hi': _str(raw['title_hi'], title)}, 'keywords': <String>[], 'fields': applyFieldSkills(fields)};
}
