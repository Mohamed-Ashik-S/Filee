import 'dart:io';

import 'package:filee_engine/filee_engine.dart';
import 'package:material_ui/material_ui.dart';

import 'agent_bench.dart';
import 'speech_lab.dart';
import 'form_read_bench.dart';
import 'funsd_bench.dart';
import 'translit_bench.dart';

/// Phase 0 lab: pick a model file on the phone and run the agent eval set on it.
/// [autoRun]: a model file name (or "first") to start at once, for runs started from the computer.
class LabScreen extends StatefulWidget {
  final List<FormSkill> forms;
  final String? autoRun;
  const LabScreen({super.key, required this.forms, this.autoRun});

  @override
  State<LabScreen> createState() => _LabScreenState();
}

class _LabScreenState extends State<LabScreen> {
  List<File> _models = [];
  String _dir = '';
  bool _gpu = true;
  AgentBench? _bench;

  @override
  void initState() {
    super.initState();
    _refresh().then((_) {
      final auto = widget.autoRun;
      if (auto == null || auto.isEmpty) return;
      if (auto == 'funsd') {
        _funsd.run();
        return;
      }
      if (auto == 'formread') {
        _formRead.run();
        return;
      }
      if (auto == 'translit') {
        _translit.run();
        return;
      }
      if (auto.startsWith('nano-')) {
        // nano-<stable|preview>-<json|tools>
        final parts = auto.split('-');
        _start(NanoRun(stage: parts.length > 1 ? parts[1] : 'stable', toolCalling: auto.endsWith('-tools')));
        return;
      }
      if (_models.isEmpty) return;
      final m = auto == 'first' ? _models.first : _models.where((f) => f.path.endsWith(auto)).firstOrNull;
      if (m != null) _start(LlamaModelRun(m, useGpu: _gpu));
    });
    _checkNano();
  }

  final _nano = <String, String>{}; // stage -> status line
  final _translit = TranslitBench();
  late final _formRead = FormReadBench(widget.forms);
  final _funsd = FunsdBench();

  Future<void> _checkNano() async {
    for (final stage in ['stable', 'preview']) {
      String line;
      try {
        final s = await NanoRun.status(stage);
        line = [s['status'], s['model'], if (s['tokenLimit'] != null) '${s['tokenLimit']} tokens', ...(s['features'] as List? ?? const [])]
            .whereType<Object>()
            .join(' · ');
      } catch (e) {
        line = 'error: $e';
      }
      if (!mounted) return;
      setState(() => _nano[stage] = line);
    }
  }

  Future<void> _refresh() async {
    final dir = await modelsDir();
    final models = await listModels();
    if (!mounted) return;
    setState(() {
      _dir = dir.path;
      _models = models;
    });
  }

  void _start(BenchModel model) {
    final b = AgentBench(model, widget.forms);
    setState(() => _bench = b);
    b.run();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final b = _bench;
    return Scaffold(
      appBar: AppBar(title: const Text('Phase 0 lab: agent'), actions: [
        IconButton(
            tooltip: 'Speech lab',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SpeechLabScreen())),
            icon: const Icon(Icons.record_voice_over)),
        IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh)),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Runs ${agentCases.length} Hindi, English and Hinglish sentences through a model on this phone and checks the actions it picks.',
            style: t.bodyMedium),
        const SizedBox(height: 8),
        SelectableText('Model folder: $_dir', style: t.bodySmall),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Use the GPU if available'),
          value: _gpu,
          onChanged: b?.running == true ? null : (v) => setState(() => _gpu = v),
        ),
        if (_models.isEmpty) const Text('No .gguf files yet. Copy one into the model folder, then tap refresh.'),
        for (final m in _models)
          Card(
            child: ListTile(
              title: Text(m.uri.pathSegments.last),
              subtitle: Text('${(m.lengthSync() / 1e9).toStringAsFixed(2)} GB'),
              trailing: FilledButton(onPressed: b?.running == true ? null : () => _start(LlamaModelRun(m, useGpu: _gpu)), child: const Text('Run')),
            ),
          ),
        const Divider(height: 32),
        Text('Gemini Nano (AICore, built into the phone)', style: t.titleMedium),
        for (final stage in ['stable', 'preview'])
          Card(
            child: ListTile(
              title: Text(stage == 'stable' ? 'Default Nano' : 'Nano 4 Fast (preview)'),
              subtitle: Text(_nano[stage] ?? 'checking…'),
              trailing: Wrap(spacing: 8, children: [
                OutlinedButton(
                    onPressed: b?.running == true ? null : () => _start(NanoRun(stage: stage)), child: const Text('JSON')),
                OutlinedButton(
                    onPressed: b?.running == true ? null : () => _start(NanoRun(stage: stage, toolCalling: true)),
                    child: const Text('Tools')),
              ]),
            ),
          ),
        const Divider(height: 32),
        Text('English letters for Devanagari names and places', style: t.titleMedium),
        ListenableBuilder(
          listenable: _translit,
          builder: (context, _) => Card(
            child: ListTile(
              title: const Text('Code converter vs Gemini Nano'),
              subtitle: Text(_translit.status.isEmpty ? '${translitCases.length} names and places' : _translit.status),
              trailing: FilledButton(onPressed: _translit.running ? null : _translit.run, child: const Text('Run')),
            ),
          ),
        ),
        const Divider(height: 32),
        Text('Reading a form from its photo', style: t.titleMedium),
        ListenableBuilder(
          listenable: _formRead,
          builder: (context, _) => Card(
            child: ListTile(
              title: const Text('Gemini Nano reads the library photos'),
              subtitle: Text(_formRead.status.isEmpty ? 'Scored against our own field list' : _formRead.status),
              trailing: FilledButton(onPressed: _formRead.running ? null : _formRead.run, child: const Text('Run')),
            ),
          ),
        ),
        ListenableBuilder(
          listenable: _funsd,
          builder: (context, _) => Card(
            child: ListTile(
              title: const Text('Scanned forms (FUNSD, answers whited out)'),
              subtitle: Text(_funsd.status.isEmpty ? 'Needs the files in files/funsd' : _funsd.status),
              trailing: FilledButton(onPressed: _funsd.running ? null : _funsd.run, child: const Text('Run')),
            ),
          ),
        ),
        if (b != null) ...[
          const Divider(height: 32),
          ListenableBuilder(listenable: b, builder: (context, _) => _results(context, b)),
        ],
      ]),
    );
  }

  Widget _results(BuildContext context, AgentBench b) {
    final t = Theme.of(context).textTheme;
    final s = b.summary;
    final good = Theme.of(context).colorScheme.primary;
    final bad = Theme.of(context).colorScheme.error;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(b.modelName, style: t.titleMedium),
      Text(b.status),
      if (b.running) const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: LinearProgressIndicator()),
      if (s.total > 0) ...[
        const SizedBox(height: 8),
        Wrap(spacing: 16, runSpacing: 8, children: [
          _stat(context, 'Correct', '${s.passed}/${s.total} (${(s.passRate * 100).round()}%)', s.passRate >= 0.9),
          _stat(context, 'Median reply', '${(s.medianMs / 1000).toStringAsFixed(1)} s', s.medianMs <= 3000),
          _stat(context, '90% of replies within', '${(s.p90Ms / 1000).toStringAsFixed(1)} s', null),
          _stat(context, 'Speed', '${b.tokensPerSecond.toStringAsFixed(1)} tok/s', null),
          _stat(context, 'Load', '${(b.loadMs / 1000).toStringAsFixed(1)} s', null),
          _stat(context, 'Peak memory', '${b.peakRssMb} MB', null),
        ]),
        const SizedBox(height: 4),
        Text('Go / no-go (plan): at least 90% correct and replies within about 3 s.', style: t.bodySmall),
      ],
      if (b.savedTo != null) SelectableText('Saved: ${b.savedTo}', style: t.bodySmall),
      const SizedBox(height: 8),
      for (final r in b.runs.reversed)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: Icon(r.result.pass ? Icons.check_circle : Icons.cancel, color: r.result.pass ? good : bad),
          title: Text('${r.result.c.id}  ·  ${(r.ms / 1000).toStringAsFixed(1)} s'),
          subtitle: Text('${r.result.c.text}\n${r.result.pass ? (r.result.reply?.actions.join(', ') ?? '') : r.result.reason}'),
          isThreeLine: true,
        ),
    ]);
  }

  Widget _stat(BuildContext context, String label, String value, bool? ok) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: ok == null ? cs.outlineVariant : (ok ? cs.primary : cs.error)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: Theme.of(context).textTheme.labelSmall),
        Text(value, style: Theme.of(context).textTheme.titleMedium),
      ]),
    );
  }
}
