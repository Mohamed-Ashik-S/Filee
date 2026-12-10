import 'package:filee_engine/filee_engine.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter/foundation.dart';

import '../app_state.dart';
import '../lab/lab_screen.dart';
import '../ui_text.dart';

/// The Phase 0 lab shows in debug builds, or in any build made with --dart-define=FILEE_LAB=true.
const showLab = kDebugMode || bool.fromEnvironment('FILEE_LAB');

class HomeScreen extends StatefulWidget {
  final FileeState state;
  const HomeScreen({super.key, required this.state});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _query = TextEditingController();
  bool _noMatch = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _find() {
    final f = matchForm(widget.state.forms, _query.text);
    setState(() => _noMatch = f == null);
    if (f != null) widget.state.open(f);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final lang = s.lang;
    final t = Theme.of(context).textTheme;
    String ui(String k) => UiText.get(k, lang);

    return Scaffold(
      appBar: AppBar(
        title: Text('Filee', style: t.headlineMedium?.copyWith(fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary)),
        actions: [
          if (showLab && s.loaded)
            IconButton(
              tooltip: 'Phase 0 lab',
              icon: const Icon(Icons.science_outlined),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LabScreen(forms: s.forms))),
            ),
          LangButton(state: s),
        ],
      ),
      body: !s.loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(ui('tagline'), style: t.bodyLarge),
                const SizedBox(height: 16),
                Text(ui('whichForm'), style: t.titleMedium),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: TextField(
                      key: const Key('search'),
                      controller: _query,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _find(),
                      onChanged: (_) => setState(() => _noMatch = false),
                      decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'pension / पैसे निकालना'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(onPressed: _find, child: Text(ui('find'))),
                ]),
                if (_noMatch) Padding(padding: const EdgeInsets.only(top: 8), child: Text(ui('noMatch'), style: TextStyle(color: Theme.of(context).colorScheme.error))),
                const SizedBox(height: 20),
                Text(ui('library'), style: t.titleMedium),
                const SizedBox(height: 8),
                for (final f in s.forms)
                  Card(
                    child: ListTile(
                      title: Text(f.title.get(lang)),
                      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        if (f.sample) Text(ui('sample'), style: TextStyle(color: Theme.of(context).colorScheme.secondary, fontSize: 12)),
                        if (f.bring.isNotEmpty) Text('${ui('keepReady')}: ${f.bring.map((b) => b.get(lang)).join(', ')}'),
                      ]),
                      onTap: () => s.open(f),
                    ),
                  ),
                Card(
                  child: ListTile(enabled: false, title: Text(ui('photo')), subtitle: Text(ui('photoSoon'))),
                ),
              ],
            ),
    );
  }
}

class LangButton extends StatelessWidget {
  final FileeState state;
  const LangButton({super.key, required this.state});

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: () => state.setLang(state.lang == Lang.en ? Lang.hi : Lang.en),
        child: Text(UiText.get('otherLang', state.lang)),
      );
}
