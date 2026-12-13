import 'package:filee_engine/filee_engine.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter/foundation.dart';

import '../app_state.dart';
import '../lab/lab_screen.dart';
import '../theme/aurora.dart';
import '../theme/logo.dart';
import '../upload/upload_screen.dart';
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

  void _scan() => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => UploadScreen(state: widget.state)));

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final lang = s.lang;
    final other = lang == Lang.en ? Lang.hi : Lang.en;
    String ui(String k) => UiText.get(k, lang);

    return Scaffold(
      body: SafeArea(
        child: !s.loaded
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    const FillyLogo(),
                    const SizedBox(width: 12),
                    const Text('Filly', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -1)),
                    const Spacer(),
                    if (showLab)
                      IconButton(
                        tooltip: 'Phase 0 lab',
                        icon: const Icon(Icons.science_outlined, color: muted),
                        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LabScreen(forms: s.forms))),
                      ),
                  ]),
                  const SizedBox(height: 18),
                  Text(ui('headline'), style: const TextStyle(fontSize: 26, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: -0.6)),
                  const SizedBox(height: 6),
                  Text(UiText.get('headline', other), style: const TextStyle(fontSize: 18, color: muted)),
                  const SizedBox(height: 18),
                  _bento(ui),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: _langButton('English', Lang.en)),
                    const SizedBox(width: 10),
                    Expanded(child: _langButton('हिन्दी', Lang.hi)),
                  ]),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    key: const Key('photo-form'),
                    onPressed: _scan,
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: Text(ui('photo'), textAlign: TextAlign.center),
                  ),
                  const SizedBox(height: 22),
                  Text(ui('whichForm'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                      child: AuroraBorder(
                        radius: BorderRadius.circular(28),
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: TextField(
                          key: const Key('search'),
                          controller: _query,
                          textInputAction: TextInputAction.search,
                          onSubmitted: (_) => _find(),
                          onChanged: (_) => setState(() => _noMatch = false),
                          decoration: const InputDecoration(border: InputBorder.none, hintText: 'pension / पैसे निकालना'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      tooltip: ui('find'),
                      style: IconButton.styleFrom(minimumSize: const Size(52, 52)),
                      onPressed: _find,
                      icon: const Icon(Icons.search),
                    ),
                  ]),
                  if (_noMatch) Padding(padding: const EdgeInsets.only(top: 8), child: Text(ui('noMatch'), style: const TextStyle(color: danger))),
                  const SizedBox(height: 18),
                  Text(ui('library'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  for (final f in s.forms) _formCard(f, ui),
                  const SizedBox(height: 12),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.verified_user_outlined, color: teal, size: 20),
                    const SizedBox(width: 10),
                    Expanded(child: Text(ui('privacy'), style: const TextStyle(fontSize: 13, color: muted))),
                  ]),
                ]),
              ),
      ),
    );
  }

  Widget _bento(String Function(String) ui) {
    Widget small(Color color, IconData icon, Color iconColor, String text, {VoidCallback? onTap}) => Expanded(
          child: SizedBox(
            width: double.infinity,
            child: BentoTile(
              color: color,
              onTap: onTap,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(icon, color: iconColor, size: 22),
                const SizedBox(height: 6),
                Text(text, style: const TextStyle(fontSize: 15, height: 1.25, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        );
    // as tall as the longest text needs, whatever the person's text size
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: BentoTile(
            color: mint,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              const SizedBox(height: 62, child: Center(child: SoundBars(heights: [24, 40, 58, 36, 22], width: 10, gap: 6, color: mintStrong))),
              const SizedBox(height: 10),
              Text(ui('tileSpeak'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(children: [
            small(peach, Icons.lock_outline, peachInk, ui('tilePrivate')),
            const SizedBox(height: 10),
            small(lilac, Icons.photo_camera_outlined, lilacInk, ui('tilePhoto'), onTap: _scan),
          ]),
        ),
      ]),
    );
  }

  Widget _langButton(String label, Lang l) {
    final on = widget.state.lang == l;
    return Semantics(
      selected: on,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(backgroundColor: on ? soft : Colors.white, side: BorderSide(color: on ? ink : line, width: on ? 2 : 1.5)),
        onPressed: () => widget.state.setLang(l),
        child: Text(label),
      ),
    );
  }

  Widget _formCard(FormSkill f, String Function(String) ui) {
    final lang = widget.state.lang;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: line, width: 1.5)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => widget.state.open(f),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(f.title.get(lang), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                  if (f.sample) Text(ui('sample'), style: const TextStyle(color: lilacInk, fontSize: 12, fontWeight: FontWeight.w600)),
                  if (f.bring.isNotEmpty)
                    Text('${ui('keepReady')}: ${f.bring.map((b) => b.get(lang)).join(', ')}', style: const TextStyle(color: muted, fontSize: 14)),
                ]),
              ),
              const Icon(Icons.chevron_right, color: muted),
            ]),
          ),
        ),
      ),
    );
  }
}

/// EN / हिं, two small segments in one pill.
class LangToggle extends StatelessWidget {
  final FileeState state;
  const LangToggle({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    Widget part(String label, Lang l) {
      final on = state.lang == l;
      return Semantics(
        button: true,
        selected: on,
        child: InkWell(
          borderRadius: BorderRadius.circular(99),
          onTap: () => state.setLang(l),
          child: Container(
            height: 34,
            constraints: const BoxConstraints(minWidth: 40),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(color: on ? ink : Colors.transparent, borderRadius: BorderRadius.circular(99)),
            child: Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: on ? Colors.white : muted)),
          ),
        ),
      );
    }

    return Center(
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(99), border: Border.all(color: line)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [part('EN', Lang.en), part('हिं', Lang.hi)]),
      ),
    );
  }
}
