// Forms Filly can fetch from the internet when the person has no copy (online app only).
// Each one is mapped by hand (assets/online/*.json) for one exact PDF, known by its SHA-256.
// If the website changes the file, the page is read like a photo instead, so a changed form is
// never filled with the old positions. If the download fails, the screen shows the link and
// steps, and the person brings the file back with "I've got the form".
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'models.dart';

const onlineFormIds = ['form-121', 'nomination-da1'];

class OnlineForm {
  final Map json;
  final String id, url, page, sha256;
  final L10n title, source;
  final List<String> keywords;
  final List<int> pages;
  final List<L10n> steps;
  OnlineForm(this.json)
      : id = '${json['id']}',
        title = L10n.fromJson(json['title']),
        keywords = ((json['keywords'] as List?) ?? const []).map((k) => '$k'.toLowerCase()).toList(),
        url = '${json['download']['url']}',
        page = '${json['download']['page'] ?? json['download']['url']}',
        sha256 = '${json['download']['sha256']}',
        source = L10n.fromJson(json['download']['source']),
        pages = ((json['download']['pages'] as List?) ?? const [1]).map((p) => (p as num).toInt()).toList(),
        steps = ((json['download']['steps'] as List?) ?? const []).map(L10n.fromJson).toList();

  /// The form, drawn on this rendered image
  FormDef toForm(Uint8List image) => FormDef.fromJson(json, imageBytes: image);
}

Future<List<OnlineForm>> loadOnlineForms() async => [
      for (final id in onlineFormIds) OnlineForm(jsonDecode(await rootBundle.loadString('assets/online/$id.json')) as Map),
    ];

/// The known form a spoken name refers to ("form 121", "15G", "nominee form"), or null
OnlineForm? matchOnline(String name, List<OnlineForm> forms) {
  final n = _words(name);
  for (final f in forms) {
    if (f.keywords.any((k) => n.contains(_words(k)))) return f;
  }
  return null;
}

/// Lower case, words separated by single spaces, with a space at each end so "form 121" never
/// matches inside "form 1210"
String _words(String s) => ' ${s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true), ' ').trim()} ';

/// The PDF at [url], or null when the site refuses, times out or sends something else
Future<Uint8List?> downloadPdf(String url, {http.Client? client, Duration timeout = const Duration(seconds: 20)}) async {
  final c = client ?? http.Client();
  try {
    final r = await c.get(Uri.parse(url), headers: {'Accept': 'application/pdf'}).timeout(timeout);
    return r.statusCode == 200 && isPdf(r.bodyBytes) ? r.bodyBytes : null;
  } catch (_) {
    return null;
  } finally {
    if (client == null) c.close();
  }
}

bool isPdf(List<int> b) => b.length > 4 && b[0] == 0x25 && b[1] == 0x50 && b[2] == 0x44 && b[3] == 0x46; // %PDF

/// A PDF drawn as one JPEG (pages one under another), with the file's SHA-256
typedef RenderedPdf = ({Uint8List image, String sha256, int pageCount});

/// A file the person picked: a PDF, or an image already turned into a JPEG
typedef PickedFile = ({bool pdf, Uint8List bytes});

/// The Android side (MainActivity.kt): PdfRenderer and the system file picker
class FormFiles {
  static const _channel = MethodChannel('filly/files');

  static Future<RenderedPdf?> render(Uint8List pdf, List<int> pages) async {
    try {
      final m = await _channel.invokeMapMethod<String, dynamic>('renderPdf', {'pdf': pdf, 'pages': pages});
      if (m == null) return null;
      return (image: m['image'] as Uint8List, sha256: '${m['sha256']}', pageCount: (m['pageCount'] as num).toInt());
    } catch (_) {
      return null;
    }
  }

  static Future<PickedFile?> pick() async {
    try {
      final m = await _channel.invokeMapMethod<String, dynamic>('pickDocument');
      if (m == null) return null;
      return (pdf: m['kind'] == 'pdf', bytes: m['bytes'] as Uint8List);
    } catch (_) {
      return null;
    }
  }
}
