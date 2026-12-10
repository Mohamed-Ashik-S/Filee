// Speech lab: the user records each test sentence once, then every speech engine hears the same recordings.
// Compares the phone's on-device recognizer (what the app uses now) with AICore speech recognition, so AICore is
// adopted only if it measures better (the user's rule).

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'agent_bench.dart' show resultsDir;
import 'speech_score.dart';

const _channel = MethodChannel('filee/speech');

class SpeechConfig {
  final String engine; // android, aicore-advanced, aicore-basic
  final String locale;
  const SpeechConfig(this.engine, this.locale);
  String get name => '$engine $locale';
  String? get aicoreMode => engine.startsWith('aicore-') ? engine.substring(7) : null;
}

/// android en-IN / hi-IN is what the app does today.
const speechConfigs = [
  SpeechConfig('android', 'en-IN'),
  SpeechConfig('android', 'hi-IN'),
  SpeechConfig('aicore-advanced', 'en-US'),
  SpeechConfig('aicore-advanced', 'en-IN'),
  SpeechConfig('aicore-advanced', 'hi-IN'),
  SpeechConfig('aicore-basic', 'en-US'),
  SpeechConfig('aicore-basic', 'hi-IN'),
];

class SpeechRun {
  final SpeechSentence s;
  final SpeechConfig c;
  final String text;
  final int ms;
  final String? error;
  final int audioMs;
  SpeechRun(this.s, this.c, this.text, this.ms, this.error, this.audioMs);

  /// The wait after the user stops talking. The phone's recognizer hears the file at real time (like a microphone),
  /// so its audio length is taken off; AICore reads the whole file at once, so its time is all wait.
  int get waitMs => c.engine == 'android' ? (ms - audioMs).clamp(0, 1 << 30) : ms;
  late final SpeechScore score = scoreSpeech(s, text);
  bool get pass => error == null && score.pass;

  Map<String, Object?> toJson() => {
        'id': s.id,
        'lang': s.lang,
        'config': c.name,
        'text': text,
        'ms': ms,
        'audio_ms': audioMs,
        'wait_ms': waitMs,
        'error': error,
        'pass': pass,
        'wer': error == null ? double.parse(score.wer.toStringAsFixed(3)) : null,
        'missing': score.missing,
      };
}

/// The app's private folder, /data/user/0/app.filee.offline/files/speech, so the computer can put test
/// recordings there too (adb run-as) and the app can read them.
Future<Directory> recordingsDir() async {
  final base = await getApplicationSupportDirectory();
  return Directory('${base.path}/speech')..createSync(recursive: true);
}

class SpeechLab extends ChangeNotifier {
  late Directory dir;
  final runs = <SpeechRun>[];
  final configStatus = <String, String>{};
  String status = '';
  bool running = false;
  String? recordingId;
  String? savedTo;

  Future<void> init() async {
    dir = await recordingsDir();
    notifyListeners();
  }

  File wav(SpeechSentence s) => File('${dir.path}/${s.id}.wav');
  bool recorded(SpeechSentence s) => wav(s).existsSync() && wav(s).lengthSync() > 44 + 3200;

  Future<void> toggleRecord(SpeechSentence s) async {
    if (recordingId == s.id) {
      await _channel.invokeMethod('stop');
      recordingId = null;
    } else {
      if (recordingId != null) await _channel.invokeMethod('stop');
      await _channel.invokeMethod('record', {'path': wav(s).path});
      recordingId = s.id;
    }
    notifyListeners();
  }

  Future<void> play(SpeechSentence s) => _channel.invokeMethod('play', {'path': wav(s).path});

  Future<void> runAll() async {
    if (running) return;
    running = true;
    runs.clear();
    savedTo = null;
    notifyListeners();
    final todo = speechSentences.where(recorded).toList();
    for (final c in speechConfigs) {
      final mode = c.aicoreMode;
      if (mode != null) {
        status = 'Checking ${c.name}…';
        notifyListeners();
        try {
          var st = (await _channel.invokeMapMethod<String, Object?>('status', {'mode': mode, 'locale': c.locale}))!['status'];
          if (st == 'downloadable' || st == 'downloading') {
            status = 'Downloading ${c.name}…';
            notifyListeners();
            st = (await _channel.invokeMapMethod<String, Object?>('download', {'mode': mode, 'locale': c.locale}))!['status'];
          }
          configStatus[c.name] = '$st';
        } on PlatformException catch (e) {
          configStatus[c.name] = 'error: ${e.message}';
        }
      }
      for (final s in todo) {
        status = '${c.name}: ${s.id}';
        notifyListeners();
        final audioMs = ((wav(s).lengthSync() - 44) / 32).round(); // 16 kHz, 16-bit mono: 32 bytes a millisecond
        try {
          final r = (await _channel.invokeMapMethod<String, Object?>('recognize', {'engine': c.engine, 'locale': c.locale, 'path': wav(s).path}))!;
          runs.add(SpeechRun(s, c, (r['text'] as String?) ?? '', (r['ms'] as num?)?.toInt() ?? 0, null, audioMs));
        } on PlatformException catch (e) {
          runs.add(SpeechRun(s, c, '', 0, '${e.code}: ${e.message}', audioMs));
        }
        debugPrint('FILEE_SPEECH ${c.name} ${s.id} "${runs.last.text}" pass=${runs.last.pass} wait=${runs.last.waitMs}ms ${runs.last.error ?? ''}');
        notifyListeners();
      }
    }
    final out = File('${(await resultsDir()).path}/speech-${DateTime.now().millisecondsSinceEpoch}.json');
    await out.writeAsString(const JsonEncoder.withIndent('  ').convert({
      'configs': configStatus,
      'summary': {for (final c in speechConfigs) c.name: {for (final l in ['en', 'hinglish']) l: summary(c, l)?.toJson()}},
      'runs': runs.map((r) => r.toJson()).toList(),
    }));
    savedTo = out.path;
    running = false;
    status = 'Done: ${todo.length} recordings × ${speechConfigs.length} engines';
    debugPrint('FILEE_SPEECH Done $savedTo');
    notifyListeners();
  }

  GroupSummary? summary(SpeechConfig c, String lang) {
    final rs = runs.where((r) => r.c == c && r.s.lang == lang).toList();
    if (rs.isEmpty) return null;
    final ok = rs.where((r) => r.error == null).toList();
    final ms = ok.map((r) => r.waitMs).toList()..sort();
    return GroupSummary(
      rs.where((r) => r.pass).length,
      rs.length,
      ok.isEmpty ? 1 : ok.map((r) => r.score.wer).reduce((a, b) => a + b) / ok.length,
      ms.isEmpty ? 0 : ms[ms.length ~/ 2],
      rs.length - ok.length,
    );
  }
}

class GroupSummary {
  final int passed, total, medianMs, errors;
  final double wer;
  const GroupSummary(this.passed, this.total, this.wer, this.medianMs, this.errors);
  Map<String, Object?> toJson() =>
      {'passed': passed, 'total': total, 'wer': double.parse(wer.toStringAsFixed(3)), 'median_wait_ms': medianMs, 'errors': errors};
}

class SpeechLabScreen extends StatefulWidget {
  final bool autoRun;
  const SpeechLabScreen({super.key, this.autoRun = false});

  @override
  State<SpeechLabScreen> createState() => _SpeechLabScreenState();
}

class _SpeechLabScreenState extends State<SpeechLabScreen> {
  final lab = SpeechLab();

  @override
  void initState() {
    super.initState();
    lab.init().then((_) {
      if (widget.autoRun) lab.runAll();
    });
    // Asks for the microphone permission once.
    SpeechToText().initialize();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Speech lab')),
      body: ListenableBuilder(
        listenable: lab,
        builder: (context, _) {
          final t = Theme.of(context).textTheme;
          final done = speechSentences.where((s) => lab.recordedSafe(s)).length;
          return ListView(padding: const EdgeInsets.all(16), children: [
            Text('Record each sentence once: tap the mic, read it in your normal voice, tap again. '
                'Then every speech engine hears the same recordings.', style: t.bodyMedium),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: Text('$done/${speechSentences.length} recorded', style: t.titleSmall)),
              FilledButton(onPressed: lab.running || done == 0 ? null : lab.runAll, child: const Text('Run all engines')),
            ]),
            if (lab.running) const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: LinearProgressIndicator()),
            if (lab.status.isNotEmpty) Text(lab.status, style: t.bodySmall),
            if (lab.savedTo != null) SelectableText('Saved: ${lab.savedTo}', style: t.bodySmall),
            if (lab.runs.isNotEmpty) _summaryTable(context),
            const Divider(height: 24),
            for (final s in speechSentences) _sentence(context, s),
          ]);
        },
      ),
    );
  }

  Widget _summaryTable(BuildContext context) {
    final t = Theme.of(context).textTheme;
    String cell(GroupSummary? g) => g == null
        ? '–'
        : '${g.passed}/${g.total} · ${(g.wer * 100).round()}% WER · ${(g.medianMs / 1000).toStringAsFixed(1)} s wait${g.errors > 0 ? ' · ${g.errors} err' : ''}';
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columnSpacing: 16,
          columns: const [
            DataColumn(label: Text('Engine')),
            DataColumn(label: Text('English')),
            DataColumn(label: Text('Hinglish')),
          ],
          rows: [
            for (final c in speechConfigs)
              DataRow(cells: [
                DataCell(Text('${c.name}${lab.configStatus[c.name] != null && lab.configStatus[c.name] != 'available' ? '\n${lab.configStatus[c.name]}' : ''}',
                    style: t.bodySmall)),
                for (final l in ['en', 'hinglish']) DataCell(Text(cell(lab.summary(c, l)), style: t.bodySmall)),
              ]),
          ],
        ),
      ),
    );
  }

  Widget _sentence(BuildContext context, SpeechSentence s) {
    final cs = Theme.of(context).colorScheme;
    final rec = lab.recordingId == s.id;
    final has = lab.recordedSafe(s);
    final results = lab.runs.where((r) => r.s == s).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(s.text, style: Theme.of(context).textTheme.titleMedium)),
            if (has && !rec) IconButton(onPressed: () => lab.play(s), icon: const Icon(Icons.play_arrow), tooltip: 'Play'),
            IconButton.filled(
              onPressed: lab.running ? null : () => lab.toggleRecord(s),
              icon: Icon(rec ? Icons.stop : Icons.mic),
              style: rec ? IconButton.styleFrom(backgroundColor: cs.error) : null,
              tooltip: rec ? 'Stop' : 'Record',
            ),
          ]),
          Text('${s.id}${has ? ' · recorded' : ''}${rec ? ' · recording…' : ''}', style: Theme.of(context).textTheme.bodySmall),
          for (final r in results)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(r.pass ? Icons.check_circle : Icons.cancel, size: 16, color: r.pass ? cs.primary : cs.error),
                const SizedBox(width: 6),
                Expanded(
                  child: Text('${r.c.name}: ${r.error ?? '"${r.text}"'}${r.error == null && !r.pass ? '  (missing ${r.score.missing.join(', ')})' : ''}',
                      style: Theme.of(context).textTheme.bodySmall),
                ),
              ]),
            ),
        ]),
      ),
    );
  }
}

extension on SpeechLab {
  bool recordedSafe(SpeechSentence s) {
    try {
      return recorded(s);
    } catch (_) {
      return false; // before init
    }
  }
}
