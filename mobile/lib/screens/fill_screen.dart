import 'package:filee_engine/filee_engine.dart';
import 'package:material_ui/material_ui.dart';

import 'package:share_plus/share_plus.dart';

import '../app_state.dart';
import '../export/form_pdf.dart';
import '../ui_text.dart';
import '../voice.dart';
import '../widgets/form_preview.dart';
import 'home_screen.dart';

/// What the phone says for a turn: the notice (error, help...) then the prompt.
String spokenText(Turn turn, Lang lang) => [noticeText(turn, lang), promptText(turn.prompt, lang)].whereType<String>().join(' ');

String? noticeText(Turn turn, Lang lang) {
  final key = turn.notice;
  if (key == null) return null;
  if (key == 'help') {
    final p = turn.prompt;
    return p is Ask ? p.field.help?.get(lang) : null;
  }
  return Messages.get(key, lang);
}

String promptText(Prompt p, Lang lang) => switch (p) {
      Ask(:final field) => field.question.get(lang),
      Confirm(:final value) => Messages.get('confirmSpeak', lang, {'digits': speakableDigits(value)}),
      Review() => '${Messages.get('reviewIntro', lang)} ${Messages.get('reviewLead', lang)}',
      Finished() => Messages.get('finished', lang),
    };

class FillScreen extends StatefulWidget {
  final FileeState state;
  final Voice voice;
  const FillScreen({super.key, required this.state, required this.voice});

  @override
  State<FillScreen> createState() => _FillScreenState();
}

class _FillScreenState extends State<FillScreen> {
  int _spokenTurn = -1;
  Lang? _spokenLang;

  void _speakIfNew() {
    final s = widget.state;
    final turn = s.turn;
    if (turn == null || (_spokenTurn == s.turnCount && _spokenLang == s.lang)) return;
    _spokenTurn = s.turnCount;
    _spokenLang = s.lang;
    widget.voice.speak([s.said, spokenText(turn, s.lang)].whereType<String>().join(' '), s.lang);
  }

  bool _makingPdf = false;

  /// Makes the PDF on the phone and opens the share sheet (save to Files, print, WhatsApp...).
  Future<void> _sharePdf(Session session, Lang lang) async {
    setState(() => _makingPdf = true);
    try {
      final file = await exportFormPdf(
        form: session.form,
        image: widget.state.images[session.form.id],
        values: session.finalValues(),
        later: session.laterFields(),
        lang: lang,
      );
      await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path, mimeType: 'application/pdf')],
        title: session.form.title.get(lang),
      ));
    } catch (e) {
      debugPrint('Filee: PDF failed ($e)');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(UiText.get('pdfFailed', lang))));
    } finally {
      if (mounted) setState(() => _makingPdf = false);
    }
  }

  void _home() {
    widget.voice.stopSpeaking();
    widget.state.home();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final session = s.session!;
    final turn = s.turn!;
    final lang = s.lang;
    final form = session.form;
    final prompt = turn.prompt;
    final asking = switch (prompt) { Ask(:final field) => field, Confirm(:final field) => field, _ => null };
    WidgetsBinding.instance.addPostFrameCallback((_) => _speakIfNew());

    final notice = noticeText(turn, lang);
    final isError = turn.notice != null && (turn.notice!.startsWith('err') || turn.notice == 'reviewNoMatch' || turn.notice == 'reviewNeedAny');

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _home();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: _home, tooltip: 'Home'),
          title: Text(form.title.get(lang), style: Theme.of(context).textTheme.titleMedium),
          actions: [
            if (s.agent != null)
              Tooltip(
                message: 'On-device AI: ${s.agent!.name}',
                child: const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Chip(label: Text('AI'), visualDensity: VisualDensity.compact)),
              ),
            LangButton(state: s),
          ],
        ),
        body: Column(children: [
          if (s.thinking) const LinearProgressIndicator(),
          Container(
            color: const Color(0xFFF1F2F7),
            constraints: BoxConstraints(maxHeight: prompt is Finished ? 420 : 240),
            alignment: Alignment.center,
            padding: const EdgeInsets.all(6),
            child: FormPreview(form: form, image: s.images[form.id], values: session.values(), lang: lang, highlight: asking?.box),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (s.said != null)
                  Container(
                    key: const Key('agent-said'),
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Theme.of(context).colorScheme.secondaryContainer, borderRadius: BorderRadius.circular(12)),
                    child: Text(s.said!),
                  ),
                if (notice != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(notice, style: TextStyle(color: isError ? Theme.of(context).colorScheme.error : null)),
                  ),
                ...switch (prompt) {
                  Ask(:final field) => _ask(context, form, field, lang),
                  Confirm() => _confirm(context, prompt, lang),
                  Review() => _review(context, session, lang),
                  Finished() => _finished(context, session, lang),
                },
              ],
            ),
          ),
        ]),
      ),
    );
  }

  List<Widget> _ask(BuildContext context, FormSkill form, SkillField field, Lang lang) {
    final t = Theme.of(context).textTheme;
    final n = form.askable.indexWhere((f) => f.id == field.id) + 1;
    String ui(String k) => UiText.get(k, lang);
    return [
      Text(UiText.get('question', lang, {'n': n, 'total': form.askable.length}), style: t.labelMedium),
      const SizedBox(height: 4),
      Text(field.question.get(lang), style: t.headlineSmall),
      if (field.helpOpen && field.help != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(field.help!.get(lang))),
      const SizedBox(height: 12),
      if (field.type == 'choice')
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final o in field.options)
            OutlinedButton(
              onPressed: () => widget.state.answer(o.en),
              child: Text(lang == Lang.hi && o.hi.isNotEmpty ? o.hi : o.en),
            ),
        ]),
      AnswerInput(
        key: ValueKey('ask-${field.id}-${widget.state.turnCount}'),
        lang: lang,
        numeric: const {'phone', 'aadhaar', 'pincode', 'number'}.contains(field.type),
        voice: widget.voice,
        onAnswer: widget.state.answer,
      ),
      Wrap(spacing: 4, children: [
        TextButton(onPressed: () => widget.state.answer('repeat'), child: Text(ui('repeat'))),
        TextButton(onPressed: () => widget.state.answer('back'), child: Text(ui('back'))),
        if (field.help != null) TextButton(onPressed: () => widget.state.answer('help'), child: Text(ui('help'))),
        TextButton(onPressed: () => widget.state.answer('i dont know'), child: Text(ui('dontKnow'))),
        TextButton(onPressed: () => widget.state.answer('skip'), child: Text(ui('skip'))),
      ]),
    ];
  }

  List<Widget> _confirm(BuildContext context, Confirm p, Lang lang) {
    final t = Theme.of(context).textTheme;
    final shown = displayValue(p.field, p.value);
    return [
      Text(p.field.label.get(lang), style: t.labelLarge),
      Text(shown, style: t.headlineMedium?.copyWith(fontWeight: FontWeight.bold, letterSpacing: 1.5)),
      const SizedBox(height: 8),
      Text(Messages.get('confirmSpeak', lang, {'digits': shown})),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: FilledButton(onPressed: () => widget.state.answer('yes'), child: Text(UiText.get('yes', lang)))),
        const SizedBox(width: 12),
        Expanded(child: OutlinedButton(onPressed: () => widget.state.answer('no'), child: Text(UiText.get('no', lang)))),
      ]),
      AnswerInput(
        key: ValueKey('confirm-${widget.state.turnCount}'),
        lang: lang,
        numeric: p.field.type != 'ifsc' && p.field.type != 'pan',
        voice: widget.voice,
        onAnswer: widget.state.answer,
      ),
    ];
  }

  List<Widget> _review(BuildContext context, Session session, Lang lang) {
    final t = Theme.of(context).textTheme;
    final values = session.values();
    final fields = session.form.fields;
    return [
      Text(Messages.get('reviewHeading', lang), style: t.headlineSmall),
      Text(Messages.get('reviewLead', lang)),
      const SizedBox(height: 8),
      for (var i = 0; i < fields.length; i++)
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: Text('${i + 1}. ${fields[i].label.get(lang)}', style: t.labelMedium),
          subtitle: Text(
            values[fields[i].id] == null ? UiText.get('notAnswered', lang) : localValue(fields[i], values[fields[i].id], lang),
            style: t.bodyLarge?.copyWith(color: values[fields[i].id] == null ? Theme.of(context).colorScheme.error : null),
          ),
          trailing: fields[i].derive?.kind == 'today'
              ? null
              : TextButton(onPressed: () => widget.state.edit(fields[i].id), child: Text(UiText.get('change', lang))),
        ),
      const SizedBox(height: 8),
      FilledButton(onPressed: () => widget.state.answer('yes'), child: Text(UiText.get('allCorrect', lang))),
      AnswerInput(key: ValueKey('review-${widget.state.turnCount}'), lang: lang, numeric: false, voice: widget.voice, onAnswer: widget.state.answer),
    ];
  }

  List<Widget> _finished(BuildContext context, Session session, Lang lang) {
    final t = Theme.of(context).textTheme;
    final values = session.finalValues();
    final form = session.form;
    final later = session.laterFields();
    return [
      Text(UiText.get('answerList', lang), style: t.titleMedium),
      for (var i = 0; i < form.fields.length; i++)
        if (values[form.fields[i].id] != null)
          Text('${i + 1}. ${form.fields[i].label.get(lang)}: ${localValue(form.fields[i], values[form.fields[i].id], lang)}'),
      if (form.handSteps.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(UiText.get('byHand', lang), style: t.titleMedium),
        for (final h in form.handSteps) Text('• ${h.text.get(lang)}'),
      ],
      if (later.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(UiText.get('stillToFind', lang), style: t.titleMedium),
        for (final f in later) Text('• ${f.label.get(lang)}${f.help != null ? ': ${f.help!.get(lang)}' : ''}'),
      ],
      const SizedBox(height: 16),
      FilledButton.icon(
        key: const Key('save-pdf'),
        onPressed: _makingPdf ? null : () => _sharePdf(session, lang),
        icon: _makingPdf
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.picture_as_pdf),
        label: Text(UiText.get(_makingPdf ? 'makingPdf' : 'savePdf', lang)),
      ),
      const SizedBox(height: 8),
      OutlinedButton(onPressed: _home, child: Text(UiText.get('newForm', lang))),
    ];
  }
}

/// Typing box, send button and mic button. Voice goes through the phone's speech recognition, on the phone.
class AnswerInput extends StatefulWidget {
  final Lang lang;
  final bool numeric;
  final Voice voice;
  final void Function(String) onAnswer;
  const AnswerInput({super.key, required this.lang, required this.numeric, required this.voice, required this.onAnswer});

  @override
  State<AnswerInput> createState() => _AnswerInputState();
}

class _AnswerInputState extends State<AnswerInput> {
  final _text = TextEditingController();
  bool _noVoice = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _send() {
    if (_text.text.trim().isEmpty) return;
    widget.onAnswer(_text.text);
    _text.clear();
  }

  Future<void> _listen() async {
    final ok = await widget.voice.listen(widget.lang, widget.onAnswer);
    if (!ok && mounted) setState(() => _noVoice = true);
  }

  @override
  Widget build(BuildContext context) {
    String ui(String k) => UiText.get(k, widget.lang);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: TextField(
              key: const Key('answer'),
              controller: _text,
              keyboardType: widget.numeric ? TextInputType.number : TextInputType.text,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _send(),
              decoration: InputDecoration(border: const OutlineInputBorder(), hintText: ui('typeAnswer')),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(onPressed: _send, child: Text(ui('send'))),
        ]),
        const SizedBox(height: 8),
        ValueListenableBuilder<bool>(
          valueListenable: widget.voice.listening,
          builder: (context, listening, _) => FilledButton.tonalIcon(
            onPressed: listening ? widget.voice.stopListening : _listen,
            icon: Icon(listening ? Icons.stop : Icons.mic),
            label: Text(listening ? ui('listening') : ui('speak')),
          ),
        ),
        ValueListenableBuilder<String>(
          valueListenable: widget.voice.heard,
          builder: (context, words, _) => words.isEmpty
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(words, key: const Key('heard'), style: Theme.of(context).textTheme.bodyLarge),
                ),
        ),
        if (_noVoice) Text(ui('noVoice'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
      ]),
    );
  }
}
