// Phase 0: runs the agent eval set (filee_engine agentCases) against a GGUF model on the phone through llama.cpp
// (llamadart), and measures what the plan's go / no-go needs: correct tool calls, time per reply, speed, memory.

import 'dart:convert';
import 'dart:io';

import 'package:filee_engine/filee_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:llamadart/llamadart.dart';
import 'package:path_provider/path_provider.dart';

/// Where model files go: /storage/emulated/0/Android/data/app.filee.offline/files/models (adb push target).
Future<Directory> modelsDir() async {
  final base = await getExternalStorageDirectory() ?? await getApplicationDocumentsDirectory();
  return Directory('${base.path}/models')..createSync(recursive: true);
}

Future<Directory> resultsDir() async {
  final base = await getExternalStorageDirectory() ?? await getApplicationDocumentsDirectory();
  return Directory('${base.path}/bench')..createSync(recursive: true);
}

/// The app's private models folder, /data/user/0/app.filee.offline/files/models. A file that adb pushes to the
/// external folder belongs to the shell user and the app cannot read it, so the computer copies models here instead:
/// adb push x.gguf /data/local/tmp/ then adb shell run-as app.filee.offline cp /data/local/tmp/x.gguf files/models/
Future<Directory> privateModelsDir() async {
  final base = await getApplicationSupportDirectory();
  return Directory('${base.path}/models')..createSync(recursive: true);
}

Future<List<File>> listModels() async {
  final found = <File>[];
  for (final dir in [await privateModelsDir(), await modelsDir()]) {
    try {
      found.addAll(dir.listSync().whereType<File>().where((f) => f.path.toLowerCase().endsWith('.gguf')));
    } on FileSystemException {
      // a folder the app cannot list (made by adb) is skipped
    }
  }
  return found..sort((a, b) => a.path.compareTo(b.path));
}

class CaseRun {
  final CaseResult result;
  final int ms;
  final int? ttftMs;
  final int completionTokens;
  final int promptTokens;
  final String raw;
  const CaseRun(this.result, this.ms, this.ttftMs, this.completionTokens, this.promptTokens, this.raw);

  Map<String, Object?> toJson() => {
        'id': result.c.id,
        'pass': result.pass,
        'reason': result.reason,
        'ms': ms,
        'ttft_ms': ttftMs,
        'prompt_tokens': promptTokens,
        'completion_tokens': completionTokens,
        'actions': result.reply?.actions.map((a) => '$a').toList(),
        'say': result.reply?.say,
        'raw': raw,
      };
}

/// One run of the eval set on one model. Listen to it for progress.
class AgentBench extends ChangeNotifier {
  final File model;
  final List<FormSkill> forms;
  final bool useGpu;
  AgentBench(this.model, this.forms, {this.useGpu = true});

  String status = 'Not started';
  bool running = false;
  int loadMs = 0;
  int peakRssMb = 0;
  String? error;
  String? savedTo;
  final runs = <CaseRun>[];

  String get modelName => model.uri.pathSegments.last;
  EvalSummary get summary => EvalSummary(runs.where((r) => r.result.pass).length, runs.length, [for (final r in runs) r.ms]);

  /// Generated tokens per second over all replies (decode speed, roughly).
  double get tokensPerSecond {
    final toks = runs.fold<int>(0, (a, r) => a + r.completionTokens);
    final ms = runs.fold<int>(0, (a, r) => a + r.ms - (r.ttftMs ?? 0));
    return ms <= 0 ? 0 : toks * 1000 / ms;
  }

  void _note(String s) {
    status = s;
    debugPrint('FILEE_BENCH $s');
    notifyListeners();
  }

  void _sampleRss() {
    final mb = ProcessInfo.currentRss ~/ (1024 * 1024);
    if (mb > peakRssMb) peakRssMb = mb;
  }

  Future<void> run() async {
    if (running) return;
    running = true;
    runs.clear();
    error = null;
    LlamaEngine? engine;
    try {
      _note('Loading $modelName (${(model.lengthSync() / 1e9).toStringAsFixed(1)} GB, ${useGpu ? 'GPU if available' : 'CPU'})…');
      final sw = Stopwatch()..start();
      engine = await LlamaEngine.load(
        LlamaModel(ModelSource.path(model.path)),
        params: ModelParams(contextSize: 4096, gpuLayers: useGpu ? ModelParams.maxGpuLayers : 0, preferredBackend: useGpu ? GpuBackend.auto : GpuBackend.cpu),
      );
      loadMs = sw.elapsedMilliseconds;
      _sampleRss();
      _note('Loaded in ${(loadMs / 1000).toStringAsFixed(1)} s');

      final byId = {for (final f in forms) f.id: f};
      for (var i = 0; i < agentCases.length; i++) {
        final c = agentCases[i];
        final form = byId[c.formId];
        if (form == null) continue;
        _note('Case ${i + 1}/${agentCases.length}: ${c.id}');
        final masked = maskNumberTokens(c.text); // numbers never reach the model
        final t = Stopwatch()..start();
        final out = await engine.create(
          [
            LlamaChatMessage.fromText(role: LlamaChatRole.system, text: agentSystemPrompt(caseState(c, form))),
            LlamaChatMessage.fromText(role: LlamaChatRole.user, text: masked.text),
          ],
          params: const GenerationParams(maxTokens: 200, temp: 0, seed: 1),
          enableThinking: false,
          responseFormat: {
            'type': 'json_schema',
            'json_schema': {'name': 'reply', 'schema': agentReplySchema(form)},
          },
        ).collect();
        final ms = t.elapsedMilliseconds;
        _sampleRss();
        final result = scoreCase(c, form, out.text, masked);
        runs.add(CaseRun(result, ms, out.usage?.timeToFirstToken?.inMilliseconds, out.usage?.completionTokens ?? 0,
            out.usage?.promptTokens ?? 0, out.text));
        debugPrint('FILEE_BENCH ${result.pass ? 'PASS' : 'FAIL'} ${c.id} ${ms}ms ${result.reason} :: ${out.text.replaceAll('\n', ' ')}');
        notifyListeners();
      }
      final s = summary;
      _note('Done: ${s.passed}/${s.total} correct, median ${s.medianMs} ms, p90 ${s.p90Ms} ms, '
          '${tokensPerSecond.toStringAsFixed(1)} tok/s, peak RSS $peakRssMb MB');
      savedTo = await _save();
      debugPrint('FILEE_BENCH_SAVED $savedTo');
    } catch (e, st) {
      error = '$e';
      _note('Error: $e');
      debugPrint('$st');
    } finally {
      await engine?.dispose();
      running = false;
      notifyListeners();
    }
  }

  Future<String> _save() async {
    final s = summary;
    final stamp = DateTime.now().toIso8601String().replaceAll(':', '-').split('.').first;
    final file = File('${(await resultsDir()).path}/agent-$modelName-$stamp.json');
    file.writeAsStringSync(const JsonEncoder.withIndent('  ').convert({
      'model': modelName,
      'model_bytes': model.lengthSync(),
      'gpu': useGpu,
      'load_ms': loadMs,
      'passed': s.passed,
      'total': s.total,
      'pass_rate': s.passRate,
      'median_ms': s.medianMs,
      'p90_ms': s.p90Ms,
      'tokens_per_second': tokensPerSecond,
      'peak_rss_mb': peakRssMb,
      'cases': [for (final r in runs) r.toJson()],
    }));
    return file.path;
  }
}
