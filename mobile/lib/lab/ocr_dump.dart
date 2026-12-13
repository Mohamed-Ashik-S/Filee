// OCR dump (lab): runs the phone's text reader (ML Kit, Devanagari model) over every picture in files/ocrtest and
// saves each result as bench/ocr-mlkit-<name>.json, so readers can be compared on the computer on the same images.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'agent_bench.dart' show resultsDir;

Future<void> runOcrDump() async {
  // getApplicationSupportDirectory is /data/user/0/app.filee.offline/files on Android
  final src = Directory('${(await getApplicationSupportDirectory()).path}/ocrtest');
  if (!src.existsSync()) {
    debugPrint('FILEE_OCRDUMP no folder ${src.path}');
    return;
  }
  final out = await resultsDir();
  final files = src.listSync().whereType<File>().where((f) => RegExp(r'\.(jpe?g|png)$').hasMatch(f.path)).toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final f in files) {
    final name = f.uri.pathSegments.last.replaceAll(RegExp(r'\.(jpe?g|png)$'), '');
    try {
      final ocr = await const MethodChannel('filee/ocr').invokeMapMethod<String, Object?>('recognize', {'path': f.path});
      await File('${out.path}/ocr-mlkit-$name.json').writeAsString(jsonEncode(ocr));
      debugPrint('FILEE_OCRDUMP $name ${(ocr?['lines'] as List?)?.length} lines ${ocr?['ms']}ms');
    } catch (e) {
      debugPrint('FILEE_OCRDUMP $name failed: $e');
    }
  }
  debugPrint('FILEE_OCRDUMP done ${files.length}');
}
