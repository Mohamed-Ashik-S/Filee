// Form-reading bench: a reader looks at the photo of a form we already know (the library's real forms) and its
// reading is scored against our hand-made skill: fields found, answer boxes in the right place, types.

import 'dart:convert';
import 'dart:io';

import 'package:filee_engine/filee_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'agent_bench.dart' show resultsDir;

/// Gemini Nano (AICore) looking at the photo itself.
Future<(String, int)> nanoReadPhoto(String imagePath, {int maxTokens = 2048}) async {
  final t = Stopwatch()..start();
  final out = await const MethodChannel('filee/aicore').invokeMapMethod<String, Object?>('generate', {
    'stage': 'stable',
    'system': 'You read paper forms carefully.',
    'user': readerPrompt,
    'image': imagePath,
    'temperature': 0.0,
    'topK': 1,
    'maxTokens': maxTokens,
  });
  return ('${out?['text'] ?? ''}', t.elapsedMilliseconds);
}

class FormReadRow {
  final String formId;
  final String reader;
  final int ms;
  final FormReadScore? score;
  final String? error;
  final String raw;
  FormReadRow(this.formId, this.reader, this.ms, this.score, this.error, this.raw);
  Map<String, Object?> toJson() => {'form': formId, 'reader': reader, 'ms': ms, 'score': score?.toJson(), 'error': error, 'raw': raw};
}

class FormReadBench extends ChangeNotifier {
  final List<FormSkill> forms;
  FormReadBench(this.forms);
  final rows = <FormReadRow>[];
  bool running = false;
  String status = '';

  Future<void> run() async {
    if (running) return;
    running = true;
    rows.clear();
    notifyListeners();
    final tmp = await getTemporaryDirectory();
    for (final form in forms.where((f) => RegExp(r'\.(jpe?g|png)$').hasMatch(f.image))) {
      final name = form.image.split('/').last;
      final file = File('${tmp.path}/$name')..writeAsBytesSync((await rootBundle.load('assets/forms/$name')).buffer.asUint8List());
      // Where the printed text is (saved, so placement can be worked on from the computer)
      try {
        final ocr = await const MethodChannel('filee/ocr').invokeMapMethod<String, Object?>('recognize', {'path': file.path});
        await File('${(await resultsDir()).path}/ocr-${form.id}.json').writeAsString(jsonEncode(ocr));
        debugPrint('FILEE_FORMREAD ocr ${form.id} ${(ocr?['lines'] as List?)?.length} lines ${ocr?['ms']}ms');
      } catch (e) {
        debugPrint('FILEE_FORMREAD ocr failed: $e');
      }
      status = 'Nano reading ${form.id}…';
      notifyListeners();
      String raw = '';
      var ms = 0;
      try {
        (raw, ms) = await nanoReadPhoto(file.path);
        final got = formFromReader(parseReaderJson(raw), image: file.path);
        rows.add(FormReadRow(form.id, 'nano-photo', ms, scoreFormRead(form, got), null, raw));
      } catch (e) {
        rows.add(FormReadRow(form.id, 'nano-photo', ms, null, '$e', raw));
      }
      final r = rows.last;
      debugPrint('FILEE_FORMREAD ${r.formId} ${r.reader} ${r.ms}ms ${r.score ?? r.error}');
      debugPrint('FILEE_FORMREAD raw ${r.raw.length > 1500 ? r.raw.substring(0, 1500) : r.raw}');
      notifyListeners();
    }
    final out = File('${(await resultsDir()).path}/formread-${DateTime.now().millisecondsSinceEpoch}.json');
    await out.writeAsString(const JsonEncoder.withIndent('  ').convert(rows.map((r) => r.toJson()).toList()));
    running = false;
    status = rows.map((r) => '${r.formId}: ${r.score ?? r.error}').join('\n');
    debugPrint('FILEE_FORMREAD Done ${out.path}');
    notifyListeners();
  }
}
