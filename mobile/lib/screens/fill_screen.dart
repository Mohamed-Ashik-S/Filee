import 'package:filee_engine/filee_engine.dart';
import 'package:material_ui/material_ui.dart';

import 'package:share_plus/share_plus.dart';

import '../app_state.dart';
import '../export/form_pdf.dart';
import '../theme/aurora.dart';
import '../theme/logo.dart';
import '../ui_text.dart';
import '../voice.dart';
import '../widgets/form_preview.dart';
import 'home_screen.dart';
import 'input_bar.dart';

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
    if (turn == null || _muted || (_spokenTurn == s.turnCount && _spokenLang == s.lang)) return;
    _spokenTurn = s.turnCount;
    _spokenLang = s.lang;
    widget.voice.speak([s.said, spokenText(turn, s.lang)].whereType<String>().join(' '), s.lang);
  }

  bool _makingPdf = false;
  bool _muted = false;

  /// The last thing typed or spoken, shown as the person's bubble. Button taps show nothing.
  String? _lastSaid;

  void _say(String text) {
    _lastSaid = text;
    widget.state.answer(text);
  }

  void _tap(String command) {
    _lastSaid = null;
    widget.state.answer(command);
  }

  /// Makes the PDF on the phone and opens the share sheet (save to Files, print, WhatsApp...).
  Future<void> _sharePdf(Session session, Lang lang) async {
    setState(() => _makingPdf = true);
    try {
      final file = await exportFormPdf(
        form: session.form,
        image: widget.state.images[session.form.id],
        values: widget.state.written(session.finalValues()),
        drawn: widget.state.drawnValues(widget.state.written(session.finalValues())),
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
    final prompt = turn.prompt;
    WidgetsBinding.instance.addPostFrameCallback((_) => _speakIfNew());
    String ui(String k) => UiText.get(k, lang);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _home();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: _home, tooltip: 'Home'),
          title: const Row(children: [FillyLogo(size: 32), SizedBox(width: 10), Flexible(child: Text('Filly', maxLines: 1))]),
          actions: [
            if (s.agent != null)
              Tooltip(
                message: 'On-device AI: ${s.agent!.name}',
                child: Center(
                  child: Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(gradient: aurora, borderRadius: BorderRadius.circular(99)),
                    child: const Text('AI', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: auroraInk)),
                  ),
                ),
              ),
            LangToggle(state: s),
            IconButton(
              tooltip: ui(_muted ? 'voiceOff' : 'voiceOn'),
              icon: Icon(_muted ? Icons.volume_off_outlined : Icons.volume_up_outlined, color: _muted ? muted : teal),
              onPressed: () {
                widget.voice.stopSpeaking();
                setState(() => _muted = !_muted);
              },
            ),
          ],
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) => Column(children: [
              if (s.thinking || s.hindiWorking) const LinearProgressIndicator(),
              ...switch (prompt) {
                Ask() || Confirm() => _talk(session, turn, lang, box.maxHeight),
                Review() => _review(session, turn, lang),
                Finished() => _finished(session, lang),
              },
            ]),
          ),
        ),
      ),
    );
  }

  /// The form in its mint tile: name, how far along, the Hindi switch and the picture.
  Widget _formCard(Session session, Lang lang, double pictureHeight, {FormBox? highlight}) {
    final s = widget.state;
    final form = session.form;
    final values = session.values();
    final total = form.askable.length;
    final n = form.askable.where((f) => values[f.id] != null).length;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: mint, borderRadius: BorderRadius.circular(24)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(form.title.get(lang), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        Row(children: [
          Expanded(
            child: Text(UiText.get('filled', lang, {'n': n, 'total': total}), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: muted)),
          ),
          // off until asked for: what is written on the form, not the language of the questions
          FilterChip(
            key: const Key('hindi-fill'),
            label: const Text('Fill हिंदी'),
            tooltip: UiText.get('fillHindi', lang),
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            backgroundColor: Colors.white,
            selectedColor: lilac,
            side: BorderSide.none,
            shape: const StadiumBorder(),
            selected: s.hindiFill,
            onSelected: s.setHindiFill,
          ),
        ]),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(value: total == 0 ? 0 : n / total, minHeight: 6, backgroundColor: const Color(0x14000000)),
        ),
        const SizedBox(height: 10),
        Container(
          constraints: BoxConstraints(maxHeight: pictureHeight),
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
          // no taller than the picture itself
          child: Center(heightFactor: 1, child: FormPreview(form: form, image: s.images[form.id], values: s.drawnValues(s.written(values)), lang: lang, highlight: highlight)),
        ),
      ]),
    );
  }

  /// A question, or a number being read back: the form on top, the talk below, the mic at the bottom.
  List<Widget> _talk(Session session, Turn turn, Lang lang, double height) {
    final s = widget.state;
    final prompt = turn.prompt;
    final field = switch (prompt) { Ask(:final field) => field, Confirm(:final field) => field, _ => null }!;
    // with the keyboard up there is little room: the picture gives way
    final picture = (height * 0.27).clamp(70.0, 220.0);
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
        child: _formCard(session, lang, picture, highlight: s.notOnPhoto.contains(field.id) ? null : field.box),
      ),
      Expanded(
        child: SingleChildScrollView(
          key: ValueKey(s.turnCount),
          reverse: true,
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ..._spoken(turn, lang),
            if (prompt is Ask) ..._ask(session.form, prompt.field, lang),
            if (prompt is Confirm) _confirm(prompt, lang),
          ]),
        ),
      ),
      AnswerInput(
        key: ValueKey('talk-${field.id}-${s.turnCount}'),
        lang: lang,
        numeric: prompt is Confirm ? field.type != 'ifsc' && field.type != 'pan' : const {'phone', 'aadhaar', 'pincode', 'number'}.contains(field.type),
        keypadTitle: field.label.get(lang),
        keypadHelp: field.help?.get(lang),
        thinking: s.thinking,
        voice: widget.voice,
        onAnswer: _say,
      ),
    ];
  }

  /// What the person just said, the agent's words and any notice.
  List<Widget> _spoken(Turn turn, Lang lang) {
    final s = widget.state;
    final notice = noticeText(turn, lang);
    final isError = turn.notice != null && (turn.notice!.startsWith('err') || turn.notice == 'reviewNoMatch' || turn.notice == 'reviewNeedAny');
    return [
      if (_lastSaid != null) UserBubble(_lastSaid!),
      if (s.said != null) BotBubble(key: const Key('agent-said'), child: Text(s.said!)),
      if (notice != null && isError)
        Container(
          margin: const EdgeInsets.only(bottom: 12, right: 28),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: dangerSoft, borderRadius: BorderRadius.circular(18)),
          child: Text(notice, style: const TextStyle(color: danger, fontWeight: FontWeight.w600)),
        ),
      if (notice != null && !isError) BotBubble(child: Text(notice)),
    ];
  }

  List<Widget> _ask(FormSkill form, SkillField field, Lang lang) {
    final n = form.askable.indexWhere((f) => f.id == field.id) + 1;
    String ui(String k) => UiText.get(k, lang);
    Widget small(String label, String command) => ActionChip(
          label: Text(label, style: const TextStyle(fontSize: 14, color: muted)),
          backgroundColor: Colors.white,
          side: const BorderSide(color: line),
          shape: const StadiumBorder(),
          onPressed: () => _tap(command),
        );
    return [
      BotBubble(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(UiText.get('question', lang, {'n': n, 'total': form.askable.length}), style: const TextStyle(fontSize: 12, color: muted, fontWeight: FontWeight.w600)),
          Text(field.question.get(lang), style: const TextStyle(fontSize: 20, height: 1.3, fontWeight: FontWeight.w600)),
          if (field.helpOpen && field.help != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(field.help!.get(lang), style: const TextStyle(color: muted))),
        ]),
      ),
      if (field.type == 'choice')
        Padding(
          padding: const EdgeInsets.only(left: 38, bottom: 10),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final o in field.options)
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(64, 48), shape: const StadiumBorder(), backgroundColor: mint, side: BorderSide.none),
                onPressed: () => _tap(o.en),
                child: Text(lang == Lang.hi && o.hi.isNotEmpty ? o.hi : o.en),
              ),
          ]),
        ),
      Padding(
        padding: const EdgeInsets.only(left: 38),
        child: Wrap(spacing: 6, children: [
          small(ui('repeat'), 'repeat'),
          small(ui('back'), 'back'),
          if (field.help != null) small(ui('help'), 'help'),
          small(ui('dontKnow'), 'i dont know'),
          small(ui('skip'), 'skip'),
        ]),
      ),
    ];
  }

  /// A number is read back before it is kept.
  Widget _confirm(Confirm p, Lang lang) {
    final shown = displayValue(p.field, p.value);
    return AuroraBorder(
      radius: BorderRadius.circular(28),
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(UiText.get('isRight', lang), style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(18), border: Border.all(color: line)),
          child: Column(children: [
            Text(p.field.label.get(lang), textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: muted)),
            FittedBox(fit: BoxFit.scaleDown, child: Text(shown, style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w700, letterSpacing: 1.5))),
            Text(Messages.get('confirmSpeak', lang, {'digits': shown}), textAlign: TextAlign.center, style: const TextStyle(color: muted)),
          ]),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: OutlinedButton(key: const Key('no'), onPressed: () => _tap('no'), child: Text(UiText.get('noChange', lang), textAlign: TextAlign.center))),
          const SizedBox(width: 10),
          Expanded(child: FilledButton(key: const Key('yes'), onPressed: () => _tap('yes'), child: Text(UiText.get('yesCorrect', lang), textAlign: TextAlign.center))),
        ]),
      ]),
    );
  }

  /// The answer as said, and under it what goes on the form when that is in Hindi.
  String _answerText(SkillField field, String? value, String? written, Lang lang) {
    final said = localValue(field, value, lang);
    return written == null || written == value ? said : '$said\n$written';
  }

  List<Widget> _review(Session session, Turn turn, Lang lang) {
    final s = widget.state;
    final values = session.values();
    final written = s.written(values);
    final fields = session.form.fields;
    return [
      Expanded(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: peach, borderRadius: BorderRadius.circular(20)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(Messages.get('reviewHeading', lang), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.4)),
                const SizedBox(height: 4),
                Text(Messages.get('reviewLead', lang), style: const TextStyle(fontSize: 15, color: muted)),
              ]),
            ),
            const SizedBox(height: 10),
            _formCard(session, lang, 180),
            const SizedBox(height: 10),
            if (s.hindiFill && s.hindiFailed) Text(UiText.get('hindiPartly', lang), style: const TextStyle(color: muted)),
            ..._spoken(turn, lang),
            for (var i = 0; i < fields.length; i++)
              _answerCard(
                label: '${i + 1}. ${fields[i].label.get(lang)}',
                value: values[fields[i].id] == null ? null : _answerText(fields[i], values[fields[i].id], written[fields[i].id], lang),
                missing: UiText.get('notAnswered', lang),
                changeLabel: UiText.get('change', lang),
                onChange: fields[i].derive?.kind == 'today'
                    ? null
                    : () {
                        _lastSaid = null;
                        s.edit(fields[i].id);
                      },
              ),
          ]),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
        child: SizedBox(
          width: double.infinity,
          child: FilledButton.icon(onPressed: () => _tap('yes'), icon: const Icon(Icons.check), label: Text(UiText.get('allCorrect', lang))),
        ),
      ),
      AnswerInput(key: ValueKey('review-${s.turnCount}'), lang: lang, numeric: false, thinking: s.thinking, voice: widget.voice, onAnswer: _say),
    ];
  }

  Widget _answerCard({required String label, required String? value, required String missing, required String changeLabel, VoidCallback? onChange}) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: line)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onChange,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 12, 8),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(label, style: const TextStyle(fontSize: 13, color: muted)),
                    Text(value ?? missing, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: value == null ? danger : ink)),
                  ]),
                ),
                if (onChange != null) Icon(Icons.edit_outlined, size: 20, color: muted, semanticLabel: changeLabel),
              ]),
            ),
          ),
        ),
      );

  List<Widget> _finished(Session session, Lang lang) {
    final values = session.finalValues();
    final written = widget.state.written(values);
    final form = session.form;
    final later = session.laterFields();
    final count = form.fields.where((f) => values[f.id] != null).length;
    const heading = TextStyle(fontSize: 17, fontWeight: FontWeight.w700);
    Widget tile(Color color, List<Widget> children) => Container(
          padding: const EdgeInsets.all(14),
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(22)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        );
    Widget stat(Color color, int n, String text) => Expanded(
          child: tile(color, [
            Text('$n', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700)),
            Text(text, style: const TextStyle(fontSize: 14, color: muted)),
          ]),
        );
    return [
      Expanded(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const CircleAvatar(radius: 24, backgroundColor: teal, child: Icon(Icons.check, color: Colors.white, size: 28)),
              const SizedBox(width: 12),
              Expanded(child: Text(UiText.get('ready', lang), style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w700, letterSpacing: -0.4))),
            ]),
            const SizedBox(height: 12),
            _formCard(session, lang, 320),
            const SizedBox(height: 10),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              stat(mint, count, UiText.get('written', lang)),
              if (form.handSteps.isNotEmpty) ...[const SizedBox(width: 10), stat(peach, form.handSteps.length, UiText.get('handCount', lang))],
            ]),
            if (form.handSteps.isNotEmpty)
              tile(peach, [
                Text(UiText.get('byHand', lang), style: heading),
                for (final (i, h) in form.handSteps.indexed)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      CircleAvatar(radius: 13, backgroundColor: teal, child: Text('${i + 1}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white))),
                      const SizedBox(width: 10),
                      Expanded(child: Text(h.text.get(lang), style: const TextStyle(fontSize: 16))),
                    ]),
                  ),
              ]),
            if (later.isNotEmpty)
              tile(lilac, [
                Text(UiText.get('stillToFind', lang), style: heading),
                for (final f in later) Text('• ${f.label.get(lang)}${f.help != null ? ': ${f.help!.get(lang)}' : ''}'),
              ]),
            tile(soft, [
              Text(UiText.get('answerList', lang), style: heading),
              const SizedBox(height: 6),
              for (var i = 0; i < form.fields.length; i++)
                if (values[form.fields[i].id] != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text('${i + 1}. ${form.fields[i].label.get(lang)}: ${_answerText(form.fields[i], values[form.fields[i].id], written[form.fields[i].id], lang)}'),
                  ),
            ]),
          ]),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FilledButton.icon(
            key: const Key('save-pdf'),
            onPressed: _makingPdf ? null : () => _sharePdf(session, lang),
            icon: _makingPdf
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.picture_as_pdf_outlined),
            label: Text(UiText.get(_makingPdf ? 'makingPdf' : 'savePdf', lang)),
          ),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: _home, child: Text(UiText.get('newForm', lang))),
        ]),
      ),
    ];
  }
}
