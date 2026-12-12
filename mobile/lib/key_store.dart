// The Gemini API key that the person types into the app (test builds only, ASK_FOR_KEY=true).
// It is kept in the app's private storage on this phone and never leaves it except to call
// Google. It is never logged, printed or sent to our server.
import 'dart:io';
import 'package:path_provider/path_provider.dart';

/// Builds made on GitHub ask for the key in the app instead of having it built in.
const askForKey = bool.fromEnvironment('ASK_FOR_KEY');

class KeyStore {
  final Future<Directory> Function() _dir;
  KeyStore({Future<Directory> Function()? dir}) : _dir = dir ?? getApplicationSupportDirectory;

  Future<File> _file() async => File('${(await _dir()).path}/gemini_key');

  Future<String> load() async {
    try {
      final f = await _file();
      return await f.exists() ? (await f.readAsString()).trim() : '';
    } catch (_) {
      return '';
    }
  }

  Future<void> save(String key) async {
    final f = await _file();
    await f.parent.create(recursive: true);
    await f.writeAsString(cleanKey(key), flush: true);
  }

  Future<void> clear() async {
    final f = await _file();
    if (await f.exists()) await f.delete();
  }
}

/// The key as pasted: no spaces or line breaks around it.
String cleanKey(String raw) => raw.trim();

/// A quick check before saving. Google decides whether it really works.
bool looksLikeKey(String raw) {
  final k = cleanKey(raw);
  return k.length >= 20 && !RegExp(r'\s').hasMatch(k);
}
