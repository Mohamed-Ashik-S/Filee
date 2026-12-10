// Phase 0: runs the agent eval set (filee_engine agentCases) against a GGUF model on the phone through llama.cpp
// (llamadart), and measures what the plan's go / no-go needs: correct tool calls, time per reply, speed, memory.

import 'dart:convert';
import 'dart:io';

import 'package:filee_engine/filee_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:llamadart/llamadart.dart';
import 'package:path_provider/path_provider.dart';

import '../agent/form_agent.dart';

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

/// What one reply cost.
typedef Reply = ({String text, int? ttftMs, int promptTokens, int outputTokens});

/// A model the bench can ask: llama.cpp with a GGUF file, or Gemini Nano through AICore.
abstract class BenchModel {
  String get name;
  String get details;
  Future<void> load();
  Future<Reply> reply(AgentCase c, FormSkill form, MaskedText masked);
  Future<void> dispose();
}

class LlamaModelRun implements BenchModel {
  final File file;
  final bool useGpu;
  LlamaModelRun(this.file, {this.useGpu = true});
  LlamaEngine? _engine;

  @override
  String get name => file.uri.pathSegments.last;
  @override
  String get details => '${(file.lengthSync() / 1e9).toStringAsFixed(1)} GB, ${useGpu ? 'GPU if available' : 'CPU'}';

  @override
  Future<void> load() async {
    _engine = await LlamaEngine.load(
      LlamaModel(ModelSource.path(file.path)),
      params: ModelParams(contextSize: 4096, gpuLayers: useGpu ? ModelParams.maxGpuLayers : 0, preferredBackend: useGpu ? GpuBackend.auto : GpuBackend.cpu),
    );
  }

  @override
  Future<Reply> reply(AgentCase c, FormSkill form, MaskedText masked) async {
    final out = await _engine!.create(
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
    return (
      text: out.text,
      ttftMs: out.usage?.timeToFirstToken?.inMilliseconds,
      promptTokens: out.usage?.promptTokens ?? 0,
      outputTokens: out.usage?.completionTokens ?? 0,
    );
  }

  @override
  Future<void> dispose() async => _engine?.dispose();
}

/// Gemini Nano through AICore (android/app/.../AiCoreBridge.kt). [stage] "stable" is the phone's default Nano;
/// "preview" asks for Nano 4 Fast. [toolCalling]: native function calls instead of the JSON reply.
class NanoRun implements BenchModel {
  static const channel = MethodChannel('filee/aicore');
  final String stage;
  final bool toolCalling;
  NanoRun({this.stage = 'stable', this.toolCalling = false});
  String model = '?';

  /// Name used in result files and for --dart-define=FILEE_BENCH, e.g. nano-preview-tools.
  @override
  String get name => 'nano-$stage-${toolCalling ? 'tools' : 'json'}';
  @override
  String get details => 'AICore $model, ${toolCalling ? 'function calling' : 'JSON reply'}';

  static Future<Map<String, Object?>> status(String stage) async =>
      Map<String, Object?>.from(await channel.invokeMethod<Map<Object?, Object?>>('status', {'stage': stage}) ?? {});

  @override
  Future<void> load() async {
    var s = await status(stage);
    if (s['status'] == 'downloadable' || s['status'] == 'downloading') {
      debugPrint('FILEE_BENCH AICore model ${s['status']}, downloading…');
      await channel.invokeMethod('download', {'stage': stage});
      s = await status(stage);
    }
    if (s['status'] != 'available') throw StateError('AICore ($stage): ${s['status']}');
    model = '${s['model']}';
    debugPrint('FILEE_BENCH AICore $stage: $s');
    if (toolCalling && !(s['features'] as List? ?? const []).contains('function_calling')) {
      throw StateError('AICore $model has no function calling');
    }
    await channel.invokeMethod('warmup', {'stage': stage});
  }

  @override
  Future<Reply> reply(AgentCase c, FormSkill form, MaskedText masked) async {
    if (toolCalling && stage == 'stable') {
      // Exactly what the app does (form_agent.dart), so the score is the app's score.
      return (text: await NanoAgent.forBench().replyJson(caseState(c, form), masked), ttftMs: null, promptTokens: 0, outputTokens: 0);
    }
    final out = Map<String, Object?>.from(await channel.invokeMethod<Map<Object?, Object?>>('generate', {
          'stage': stage,
          'system': agentSystemPrompt(caseState(c, form), toolCalling: toolCalling),
          'user': masked.text,
          'temperature': 0.0,
          'topK': 1,
          'maxTokens': 200,
          if (toolCalling) 'tools': agentFunctionDeclarations(form),
          if (toolCalling) 'maxRounds': 4,
        }) ??
        {});
    var text = '${out['text'] ?? ''}';
    if (toolCalling) {
      final calls = [
        for (final call in (out['calls'] as List? ?? const []).cast<Map<Object?, Object?>>())
          (name: '${call['name']}', args: {for (final e in (call['args'] as Map).entries) '${e.key}': '${e.value}'}),
      ];
      text = replyFromCalls(calls, text);
    }
    return (text: text, ttftMs: null, promptTokens: (out['promptTokens'] as int?) ?? 0, outputTokens: (out['outputTokens'] as int?) ?? 0);
  }

  @override
  Future<void> dispose() async {}
}

/// One run of the eval set on one model. Listen to it for progress.
class AgentBench extends ChangeNotifier {
  final BenchModel model;
  final List<FormSkill> forms;
  AgentBench(this.model, this.forms);

  String status = 'Not started';
  bool running = false;
  int loadMs = 0;
  int peakRssMb = 0;
  String? error;
  String? savedTo;
  final runs = <CaseRun>[];

  String get modelName => model.name;
  EvalSummary get summary => EvalSummary(runs.where((r) => r.result.pass).length, runs.length, [for (final r in runs) r.ms]);

  /// Generated tokens per second over all replies (roughly; includes reading the prompt when the time to the
  /// first token is not known).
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
    try {
      _note('Loading $modelName (${model.details})…');
      final sw = Stopwatch()..start();
      await model.load();
      loadMs = sw.elapsedMilliseconds;
      _sampleRss();
      _note('Loaded in ${(loadMs / 1000).toStringAsFixed(1)} s: ${model.details}');

      final byId = {for (final f in forms) f.id: f};
      for (var i = 0; i < agentCases.length; i++) {
        final c = agentCases[i];
        final form = byId[c.formId];
        if (form == null) continue;
        _note('Case ${i + 1}/${agentCases.length}: ${c.id}');
        final masked = maskNumberTokens(c.text); // numbers never reach the model
        final t = Stopwatch()..start();
        Reply out;
        try {
          out = await model.reply(c, form, masked);
        } on PlatformException catch (e) {
          out = (text: 'error: ${e.code} ${e.message}', ttftMs: null, promptTokens: 0, outputTokens: 0);
        }
        final ms = t.elapsedMilliseconds;
        _sampleRss();
        final result = scoreCase(c, form, out.text, masked);
        runs.add(CaseRun(result, ms, out.ttftMs, out.outputTokens, out.promptTokens, out.text));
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
      await model.dispose();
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
      'details': model.details,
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
