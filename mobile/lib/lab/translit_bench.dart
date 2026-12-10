// Transliteration bench: the code converter (filee_engine toLatin) against Gemini Nano on the same Devanagari
// names and places. Nano is used in the app only if it gets more right (the user's rule for AICore).

import 'dart:convert';
import 'dart:io';

import 'package:filee_engine/filee_engine.dart';
import 'package:flutter/foundation.dart';

import '../agent/nano_latin.dart';
import 'agent_bench.dart' show resultsDir;

class TranslitRow {
  final TranslitCase c;
  final String code;
  final String nano;
  final int nanoMs;
  TranslitRow(this.c, this.code, this.nano, this.nanoMs);
  bool get codeOk => c.accepts(code);
  bool get nanoOk => c.accepts(nano);
  String get picked => pickLatin(code, nano); // what the app writes
  bool get pickedOk => c.accepts(picked);
  Map<String, Object?> toJson() =>
      {'devanagari': c.devanagari, 'kind': c.kind, 'code': code, 'code_ok': codeOk, 'nano': nano, 'nano_ok': nanoOk, 'nano_ms': nanoMs, 'picked': picked, 'picked_ok': pickedOk};
}

class TranslitBench extends ChangeNotifier {
  final rows = <TranslitRow>[];
  bool running = false;
  String status = '';
  String? savedTo;

  int get codeOk => rows.where((r) => r.codeOk).length;
  int get nanoOk => rows.where((r) => r.nanoOk).length;
  int get pickedOk => rows.where((r) => r.pickedOk).length;
  int get medianMs {
    final ms = rows.map((r) => r.nanoMs).toList()..sort();
    return ms.isEmpty ? 0 : ms[ms.length ~/ 2];
  }

  Future<void> run() async {
    if (running) return;
    running = true;
    rows.clear();
    notifyListeners();
    for (final c in translitCases) {
      final code = toLatin(c.devanagari);
      var nano = '';
      final t = Stopwatch()..start();
      try {
        nano = await NanoLatin.convert(c.devanagari);
      } catch (e) {
        nano = 'error: $e';
      }
      rows.add(TranslitRow(c, code, nano, t.elapsedMilliseconds));
      final r = rows.last;
      debugPrint('FILEE_TRANSLIT ${c.devanagari} code=${r.code}${r.codeOk ? '' : ' X'} nano=${r.nano}${r.nanoOk ? '' : ' X'} ${r.nanoMs}ms');
      status = '${rows.length}/${translitCases.length}';
      notifyListeners();
    }
    final out = File('${(await resultsDir()).path}/translit-${DateTime.now().millisecondsSinceEpoch}.json');
    await out.writeAsString(const JsonEncoder.withIndent('  ').convert({
      'code_ok': codeOk,
      'nano_ok': nanoOk,
      'picked_ok': pickedOk,
      'total': rows.length,
      'nano_median_ms': medianMs,
      'system': NanoLatin.system,
      'rows': rows.map((r) => r.toJson()).toList(),
    }));
    savedTo = out.path;
    running = false;
    status = 'Code $codeOk/${rows.length}, Nano $nanoOk/${rows.length}, Nano with the check $pickedOk/${rows.length}, Nano median $medianMs ms';
    debugPrint('FILEE_TRANSLIT Done $status $savedTo');
    notifyListeners();
  }
}
