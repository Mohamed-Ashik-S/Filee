// Scan check (lab): makes a scan of every kept capture and saves the picture, its text lines and pixels, so the
// clean-up can be judged on the computer. The AI model is not used.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../upload/photo_reader.dart';

Future<void> runScanCheck() async {
  final base = (await getExternalStorageDirectory())!;
  final tmp = await getTemporaryDirectory();
  final captures = Directory('${base.path}/capture').listSync().whereType<Directory>().toList()..sort((a, b) => a.path.compareTo(b.path));
  for (final c in captures) {
    final id = c.path.split('/').last;
    try {
      final photo = File('${tmp.path}/$id.jpg')..writeAsBytesSync(File('${c.path}/scan.jpg').readAsBytesSync());
      final t = Stopwatch()..start();
      final s = await scanPhoto(photo.path);
      final dir = Directory('${base.path}/scan/$id')..createSync(recursive: true);
      await File('${dir.path}/read.jpg').writeAsBytes(await File(s.image).readAsBytes());
      await File('${dir.path}/ocr.json').writeAsString(jsonEncode(s.ocr));
      await File('${dir.path}/gray.pgm').writeAsBytes([...ascii.encode('P5\n${s.gray.width} ${s.gray.height}\n255\n'), ...s.gray.pixels]);
      debugPrint('FILEE_SCAN $id ${s.page.lines.length} lines ${t.elapsedMilliseconds}ms');
    } catch (e) {
      debugPrint('FILEE_SCAN $id failed: $e');
    }
  }
  debugPrint('FILEE_SCAN done');
}
