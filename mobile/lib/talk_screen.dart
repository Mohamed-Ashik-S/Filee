// The Fillyyy screen: one conversation. The form fills live at the top, the chat is in the middle,
// and the box at the bottom is where Wispr Flow types (it sends by itself when Wispr stops).
// Bottom sheets handle typing numbers, confirming, find-it guides, photos, review and the result.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'agent_core.dart';
import 'api.dart';
import 'form_painter.dart';
import 'key_store.dart';
import 'format.dart';
import 'models.dart';
import 'photo_guide.dart';
import 'say.dart';
import 'scan.dart';
import 'script_lang.dart';
import 'strings.dart';
import 'voice.dart';

const indigo = Color(0xFF4F46E5);
const indigoDark = Color(0xFF4338CA);
const amber = Color(0xFFF59E0B);
const green = Color(0xFF059669);
const maxRounds = 5;
const libraryIds = ['manipur-old-age-pension', 'au-withdrawal-slip', 'bank-account', 'old-age-pension'];

enum Mood { idle, thinking, speaking, listening }

class Msg {
  final String who; // you, fillyyy, app, err
  final String text;
  const Msg(this.who, this.text);
}

class TalkScreen extends StatefulWidget {
  const TalkScreen({super.key});
  @override
  State<TalkScreen> createState() => _TalkScreenState();
}

class _TalkScreenState extends State<TalkScreen> implements AgentUi {
  final api = Api();
  final voice = Voice();
  final input = TextEditingController();
  final focus = FocusNode();
  final chatScroll = ScrollController();
  final msgs = <Msg>[];
  Session? session;
  ui.Image? formImage;
  String? highlightId;
  bool started = false, busy = false, sheetOpen = false;
  // In-screen panel (confirm, review, guide, photo, result). Not a pop-up, so the text box keeps
  // focus and the Wispr Flow button stays on screen.
  String panelTitle = '';
  Widget Function(BuildContext ctx)? panelBody;
  VoidCallback? panelDismiss;
  bool get anyOpen => sheetOpen || panelBody != null;
  Mood mood = Mood.idle;
  final queue = <String>[];
  List<String> pendingSpeech = [];
  Timer? autoSend;
  String lastText = '';
  String lang = 'en';
  /// The language of Fillyyy's last reply when it is neither Hindi nor English (ta-IN, bn-IN...);
  /// the screen stays in English or Hindi, but the mic listens in this language.
  String? _otherLocale;
  String get speechLocale => _otherLocale ?? localeForAppLang(lang);
  bool keyboard = true; // Wispr Flow only shows its button while a keyboard is up

  String t(String k) => tr(lang, k);

  @override
  void initState() {
    super.initState();
    voice.init();
    voice.onMissingVoice = (locale) {
      if (!mounted) return;
      final names = localeNames[locale];
      final name = names == null ? locale : (lang == 'hi' ? names.$2 : names.$1);
      addMsg('app', t('noVoice').replaceAll('{language}', name));
    };
    lang = ui.PlatformDispatcher.instance.locale.languageCode == 'hi' ? 'hi' : 'en';
    Api.loadKey().then((_) { if (mounted) setState(() {}); });
    _loadLibrary();
  }

  Future<void> _loadLibrary() async {
    final forms = <FormDef>[];
    for (final id in libraryIds) {
      final j = jsonDecode(await rootBundle.loadString('assets/forms/$id.json')) as Map;
      final img = '${j['image']}'.replaceFirst(RegExp(r'^forms/'), '').replaceFirst(RegExp(r'\.svg$'), '.png');
      forms.add(FormDef.fromJson(j, imageAsset: 'assets/forms/$img'));
    }
    setState(() => session = Session(forms)..lang = lang);
  }

  // ---------- small helpers ----------
  void addMsg(String who, String text) {
    setState(() => msgs.add(Msg(who, text)));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (chatScroll.hasClients) chatScroll.animateTo(chatScroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
  }

  void setMood(Mood m) { if (mounted) setState(() => mood = m); }

  Future<void> sayAloud(List<String> lines) => voice.say(lines, lang, onState: (on) => setMood(on ? Mood.speaking : (busy ? Mood.thinking : Mood.idle)));

  Future<void> interrupt() async { await voice.stop(); if (!busy) setMood(Mood.idle); }

  Future<ui.Image> _decode(FormDef f) async {
    final bytes = f.imageBytes != null ? Uint8List.fromList(f.imageBytes!) : (await rootBundle.load(f.imageAsset!)).buffer.asUint8List();
    return decodeImageFromList(bytes);
  }

  void closeSheet() {
    if (sheetOpen && mounted) { Navigator.of(context).pop(); sheetOpen = false; }
    if (panelBody != null && mounted) setState(() { panelBody = null; panelDismiss = null; });
    raiseKeyboard();
  }

  /// Wispr Flow shows its button only while the text box is focused with the phone keyboard up.
  /// After our number keypad or a panel closes, focus alone may not bring the keyboard back, so ask
  /// for it explicitly (unless the person hid it with the keyboard button, or our keypad is open).
  void raiseKeyboard() {
    if (!mounted || !keyboard) return;
    Future.delayed(const Duration(milliseconds: 200), () {
      if (!mounted || sheetOpen || !keyboard) return;
      focus.requestFocus();
      SystemChannels.textInput.invokeMethod('TextInput.show');
    });
  }

  void openPanel(String title, Widget Function(BuildContext ctx) body, {VoidCallback? onDismiss}) {
    if (sheetOpen && mounted) { Navigator.of(context).pop(); sheetOpen = false; }
    setState(() { panelTitle = title; panelBody = body; panelDismiss = onDismiss; });
    raiseKeyboard();
  }

  Widget _panel() => Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.5),
        margin: const EdgeInsets.fromLTRB(10, 0, 10, 6),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFE0E4FF), width: 1.5),
            boxShadow: const [BoxShadow(color: Color(0x26312E81), blurRadius: 24, offset: Offset(0, -4))]),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 6, 8, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Expanded(child: Text(panelTitle, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
              IconButton(onPressed: () { final d = panelDismiss; closeSheet(); d?.call(); }, icon: const Icon(Icons.close)),
            ]),
            Padding(padding: const EdgeInsets.only(right: 8), child: panelBody!(context)),
          ]),
        ),
      );

  Future<T?> openSheet<T>(String title, Widget Function(BuildContext ctx) body, {VoidCallback? onDismiss}) async {
    closeSheet();
    sheetOpen = true;
    final r = await showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(18, 0, 18, 18 + MediaQuery.of(ctx).viewInsets.bottom),
        child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          body(ctx),
        ])),
      ),
    );
    final wasOpen = sheetOpen;
    sheetOpen = false;
    if (wasOpen && r == null) onDismiss?.call();
    raiseKeyboard();
    return r;
  }

  Widget formView({double? maxHeight, List<Box> glow = const [], String? highlight}) {
    final s = session!;
    if (s.form == null || formImage == null) return const SizedBox.shrink();
    final img = formImage!;
    final paper = AspectRatio(
      aspectRatio: img.width / img.height,
      child: CustomPaint(painter: FormPainter(img, s.form!, Map.of(s.answers), highlightId: highlight, glow: glow)),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: maxHeight == null ? paper : ConstrainedBox(constraints: BoxConstraints(maxHeight: maxHeight), child: SingleChildScrollView(child: paper)),
    );
  }

  // ---------- AgentUi: what each tool does on screen ----------
  @override
  Future<void> openForm(FormDef form) async {
    final img = await _decode(form);
    setState(() { formImage = img; highlightId = null; });
    addMsg('app', form.title.of(lang));
  }

  @override
  Future<void> requestPhoto() async {
    openPanel(t('photoTitle'), (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PhotoGuide(lang),
      const SizedBox(height: 14),
      FilledButton.icon(onPressed: () { closeSheet(); _photo(ImageSource.camera); }, icon: const Icon(Icons.photo_camera), label: Text(t('takePhoto'))),
      const SizedBox(height: 8),
      OutlinedButton.icon(onPressed: () { closeSheet(); _photo(ImageSource.gallery); }, icon: const Icon(Icons.image), label: Text(t('choosePhoto'))),
    ]), onDismiss: () {
      if (session!.awaiting?.kind == 'photo') { session!.awaiting = null; send('[app: the person closed the camera without a photo]', hidden: true); }
    });
    pendingSpeech.add('${(photoTips[lang] ?? photoTips['en']!).join(lang == 'hi' ? '। ' : '. ')}${lang == 'hi' ? '।' : '.'}');
  }

  @override
  Future<void> refresh(String fieldId) async => setState(() => highlightId = fieldId);

  @override
  Future<void> openKeypad(FieldDef f) async {
    setState(() => highlightId = f.id);
    final ctl = TextEditingController();
    String err = '';
    final numeric = ['number', 'aadhaar', 'phone', 'pincode'].contains(f.type);
    void done(StateSetter set) {
      final r = typedValue(session!, f, ctl.text);
      if (!r.ok) {
        set(() => err = lang == 'hi' ? (reasonsHi[r.errKey] ?? r.reason) : r.reason);
        return;
      }
      sheetOpen = false;
      Navigator.of(context).pop(true);
      setState(() => highlightId = f.id);
      addMsg('app', '${f.label.of(lang)}: ${t('typed')}');
      send('[app: the person typed ${f.id}; it is filled and confirmed]', hidden: true);
    }
    openSheet<bool>('${t('typeTitle')}: ${f.label.of(lang)}', (ctx) => StatefulBuilder(builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(t('typeWhy'), style: const TextStyle(color: Colors.black54)),
      const SizedBox(height: 12),
      TextField(
        controller: ctl,
        autofocus: true,
        keyboardType: numeric ? TextInputType.number : (f.type == 'email' ? TextInputType.emailAddress : TextInputType.text),
        textCapitalization: f.type == 'ifsc' ? TextCapitalization.characters : TextCapitalization.none,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: 2),
        decoration: const InputDecoration(border: OutlineInputBorder()),
        onSubmitted: (_) => done(set),
      ),
      if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err, style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w600))),
      if (f.help != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(f.help!.of(lang), style: const TextStyle(color: Colors.black54))),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(child: OutlinedButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(t('cancel')))),
        const SizedBox(width: 10),
        Expanded(child: FilledButton(onPressed: () => done(set), child: Text(t('done')))),
      ]),
      TextButton(onPressed: () {
        sheetOpen = false;
        Navigator.of(ctx).pop(true);
        session!.awaiting = null;
        session!.typingDeclined.add(f.id);
        send('[app: the person wants to say ${f.id} instead of typing it]', hidden: true);
      }, child: Text(t('sayInstead'))),
    ])), onDismiss: () {
      if (session!.awaiting?.kind == 'typing') { session!.awaiting = null; session!.typingDeclined.add(f.id); send('[app: the person closed the keypad without typing ${f.id}]', hidden: true); }
    });
  }

  @override
  Future<void> showConfirm(List<FieldDef> fields) async {
    setState(() => highlightId = fields.first.id);
    openPanel(t('confirmTitle'), (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final f in fields)
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0xFFEEF0FF), borderRadius: BorderRadius.circular(14)),
          child: Column(children: [
            Text(f.label.of(lang), style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(localValue(f, session!.answers[f.id], lang), textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: indigoDark, letterSpacing: 1.5)),
          ]),
        ),
      Row(children: [
        Expanded(child: OutlinedButton(onPressed: () { closeSheet(); userSays(lang == 'hi' ? 'नहीं' : 'no'); }, child: Text(t('no')))),
        const SizedBox(width: 10),
        Expanded(child: FilledButton(style: FilledButton.styleFrom(backgroundColor: green), onPressed: () { closeSheet(); userSays(lang == 'hi' ? 'हाँ' : 'yes'); }, child: Text(t('yes')))),
      ]),
    ]));
    pendingSpeech.add(fields.map((f) => '${f.label.of(lang)}: ${spokenValue(f, session!.answers[f.id] ?? '', lang)}').join('. '));
  }

  @override
  Future<void> showGuide(FieldDef f) async {
    setState(() => highlightId = f.id);
    openPanel('${t('guideTitle')}: ${f.label.of(lang)}', (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(f.help?.of(lang) ?? '', style: const TextStyle(fontSize: 17)),
      const SizedBox(height: 14),
      FilledButton(onPressed: closeSheet, child: Text(t('close'))),
    ]));
  }

  @override
  Future<void> setLang(String l) async => setState(() { lang = l; session!.lang = l; _otherLocale = null; });

  /// Keep the app in step with the language Fillyyy just replied in (read from the reply's
  /// letters): Hindi or English switch the screen too; any other language only the mic.
  Future<void> _followReplyLanguage(List<String> said) async {
    final text = said.join(' ');
    if (letterCounts(text).values.fold(0, (a, b) => a + b) < 4) return; // too short to tell ("OK", a number)
    final locale = dominantLocale(text);
    if (locale == null) return;
    final appLang = appLangFor(locale);
    if (appLang == null) {
      _otherLocale = locale;
    } else if (appLang != lang) {
      await setLang(appLang);
    } else {
      _otherLocale = null;
    }
  }

  @override
  Future<void> showReview() async {
    setState(() => highlightId = null);
    final s = session!;
    openPanel(t('reviewTitle'), (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      formView(),
      const SizedBox(height: 12),
      for (final f in s.form!.fields)
        if ((s.answers[f.id] ?? '').isNotEmpty)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(color: const Color(0xFFF5F6FB), borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Expanded(child: Text(f.label.of(lang), style: const TextStyle(color: Colors.black54))),
              Flexible(child: Text(localValue(f, s.answers[f.id], lang), textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w700))),
            ]),
          ),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: OutlinedButton(onPressed: () { closeSheet(); }, child: Text(t('changeSomething')))),
        const SizedBox(width: 10),
        Expanded(child: FilledButton(style: FilledButton.styleFrom(backgroundColor: green), onPressed: () { closeSheet(); userSays(lang == 'hi' ? 'हाँ, सब सही है' : 'yes, all correct'); }, child: Text(t('allCorrect')))),
      ]),
    ]));
  }

  @override
  Future<void> finish() async {
    setState(() => highlightId = null);
    final s = session!;
    final glow = s.form!.handSteps.map((h) => h.box).whereType<Box>().toList();
    openPanel(t('resultTitle'), (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      formView(glow: glow),
      if (s.form!.handSteps.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(t('byHand'), style: const TextStyle(fontWeight: FontWeight.w700)),
        for (final h in s.form!.handSteps) Padding(padding: const EdgeInsets.only(top: 6), child: Text('• ${h.label.of(lang)}: ${h.text.of(lang)}')),
      ],
      const SizedBox(height: 14),
      Row(children: [
        Expanded(child: FilledButton.icon(onPressed: _share, icon: const Icon(Icons.share), label: Text(t('share')))),
        const SizedBox(width: 10),
        Expanded(child: OutlinedButton(onPressed: () { closeSheet(); _restart(); }, child: Text(t('again')))),
      ]),
    ]));
  }

  Future<void> _share() async {
    final s = session!;
    final png = await renderPng(formImage!, s.form!, s.answers);
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/${s.form!.id}-filled.png');
    await file.writeAsBytes(png);
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], text: s.form!.title.of(lang)));
  }

  void _restart() {
    voice.stop();
    setState(() {
      session = Session(session!.library)..lang = lang;
      msgs.clear();
      formImage = null;
      highlightId = null;
      started = false;
    });
  }

  // The "Scan a form" button: the same picture guide and spoken tips as asking by voice
  Future<void> _scanButton() async {
    if (busy) return;
    await interrupt();
    session!.awaiting = const Awaiting('photo');
    await requestPhoto();
    final tips = pendingSpeech;
    pendingSpeech = [];
    sayAloud(tips);
  }

  // ---------- photo of a new form ----------
  Future<void> _photo(ImageSource src) async {
    await interrupt();
    final bytes = await scanForm(fromGallery: src == ImageSource.gallery);
    if (bytes == null) { session!.awaiting = null; send('[app: the person did not take a photo]', hidden: true); return; }
    openPanel(t('photoTitle'), (ctx) => Row(children: [const CircularProgressIndicator(), const SizedBox(width: 14), Expanded(child: Text(t('reading')))]));
    sayAloud([t('reading')]);
    try {
      final out = await api.extract(bytes);
      closeSheet();
      session!.awaiting = null;
      if (out['mode'] == 'real' && out['form'] != null) {
        final form = FormDef.fromJson(out['form'] as Map, imageBytes: bytes, uploaded: true);
        openFormIn(session!, form);
        await openForm(form);
        send('[app: the photo was read: "${form.title.en}" with fields ${form.fields.map((f) => f.id).join(', ')}]', hidden: true);
      } else {
        send('[app: no photo reader on the server; ask the person to pick a form from the library]', hidden: true);
      }
    } catch (e) {
      closeSheet();
      session!.awaiting = null;
      if (e is ApiError && e.code == 'bad_key') {
        addMsg('err', t('keyRejected'));
        _askKey(rejected: true);
        return;
      }
      send('[app: the photo could not be read ($e); ask the person to try again with a clearer photo, or pick a form from the library]', hidden: true);
    }
  }

  // ---------- the agent loop ----------
  void _addUserContent(String text) {
    final c = session!.contents;
    if (c.isNotEmpty && c.last['role'] == 'user') {
      (c.last['parts'] as List).add({'text': text});
    } else {
      c.add({'role': 'user', 'parts': [{'text': text}]});
    }
  }

  Future<void> runAgent() async {
    final s = session!;
    busy = true;
    setMood(Mood.thinking);
    var spoken = <String>[];
    var failed = false, badKey = false;
    try {
      final turn = await agentTurn(s,
          callModel: () => api.agent({
                'contents': s.contents,
                'skill': buildSkill(s.form, lang),
                'catalog': buildCatalog(s.library),
                'state': stateSummary(s),
                'lang': lang,
              }),
          ui: this,
          maxRounds: maxRounds,
          fastPath: true,
          onSay: (said) => addMsg('fillyyy', said));
      spoken = turn.spoken;
      // "yes" or "all correct" (often a button tap) never switches the screen to another language
      final last = s.heard.isEmpty ? '' : s.heard.last;
      if (yesNo(last) == null || hasDevanagari(last)) await _followReplyLanguage(spoken);
    } on ApiError catch (e) {
      failed = true;
      if (e.code == 'bad_key') {
        badKey = true;
        addMsg('err', t('keyRejected'));
        spoken.add(t('keyRejected'));
      } else {
        addMsg('err', e.code == 'network' ? e.message : '${t('error')} (${e.message})');
        spoken.add(t('error'));
      }
    } catch (e) {
      failed = true;
      addMsg('err', '${t('error')} ($e)');
      spoken.add(t('error'));
    } finally {
      busy = false;
      setMood(Mood.idle);
    }
    if (badKey) {
      // Ask for the key again, then retry the same turn with the new key
      sayAloud(spoken);
      if (await _askKey(rejected: true)) runAgent();
      return;
    }
    if (!failed) await _enforceNextStep();
    // Never end a turn in silence: if the model said nothing, the app says the next step itself
    if (spoken.isEmpty) {
      final line = silentTurnLine(s);
      final said = line.key == 'askField' ? t('askField').replaceAll('{field}', line.field!.label.of(lang)) : t(line.key);
      addMsg('fillyyy', said);
      spoken.add(said);
      _addUserContent('[app: the app said to the person: "$said"]');
    }
    // The box on the form shows the field being asked now, not the one just filled
    if (s.form != null && s.awaiting == null && !anyOpen) {
      final next = missing(s);
      setState(() => highlightId = next.isEmpty ? null : next.first.id);
    }
    final extra = pendingSpeech;
    pendingSpeech = [];
    sayAloud([...spoken, ...extra]);
    if (queue.isNotEmpty) send(queue.removeAt(0));
  }

  /// The app, not the model, makes sure spoken numbers get confirmed and typed fields get the keypad.
  /// The keypad follows a fixed rule (nextTypedField), never the model's words.
  Future<void> _enforceNextStep() async {
    final s = session!;
    if (s.form == null || s.awaiting != null || anyOpen) return;
    if (s.unconfirmed.isNotEmpty) {
      final ids = s.unconfirmed.toList();
      s.awaiting = Awaiting('confirm', ids);
      await showConfirm(ids.map((id) => s.form!.fields.firstWhere((f) => f.id == id)).toList());
      _addUserContent('[app: the app is showing ${ids.join(', ')} for the person to confirm]');
      return;
    }
    final f = nextTypedField(s);
    if (f != null) {
      s.awaiting = Awaiting('typing', [f.id]);
      await openKeypad(f);
      _addUserContent('[app: the keypad is open for ${f.id}]');
    }
  }

  /// text: what the person said; hidden: an app event, not shown as a bubble
  void send(String text, {bool hidden = false}) {
    final tx = text.trim();
    if (tx.isEmpty || session == null) return;
    if (busy) { queue.add(tx); return; }
    if (!hidden && anyOpen) {
      closeSheet();
      final k = session!.awaiting?.kind;
      if (k == 'typing') session!.typingDeclined.addAll(session!.awaiting!.ids);
      if (k == 'typing' || k == 'photo') session!.awaiting = null;
    }
    if (!hidden) addMsg('you', tx);
    _addUserContent(hidden ? tx : prepareUserMessage(session!, tx));
    runAgent();
  }

  void userSays(String text) { interrupt(); send(text); }

  // ---------- input: Wispr Flow types into the box; we send by ourselves when it stops ----------
  void _onChanged(String v) {
    autoSend?.cancel();
    if (mood == Mood.speaking) interrupt(); // talking over Fillyyy stops it
    final jump = v.length - lastText.length;
    lastText = v;
    if (jump >= 2 && v.trim().isNotEmpty) {
      autoSend = Timer(const Duration(milliseconds: 900), _submit);
      setState(() {});
    }
  }

  void _submit() {
    autoSend?.cancel();
    final v = input.text;
    input.clear();
    lastText = '';
    userSays(v);
    raiseKeyboard();
  }

  // ---------- the Fillyyy keyboard (android FillyyyKeyboard.kt) ----------
  static const _kbChannel = MethodChannel('fillyyy/keyboard');

  Future<void> _keyboardSetup() async {
    var enabled = false, current = false;
    try {
      final st = await _kbChannel.invokeMapMethod<String, dynamic>('status') ?? const {};
      enabled = st['enabled'] == true;
      current = st['current'] == true;
    } catch (_) {}
    if (!mounted) return;
    Widget step(String label, bool done, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: done
              ? OutlinedButton.icon(onPressed: onTap, icon: const Icon(Icons.check_circle, color: green), label: Text(label))
              : FilledButton(onPressed: onTap, child: Text(label)),
        );
    openPanel(t('kbTitle'), (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(current ? t('kbOn') : t('kbWhy'), style: const TextStyle(fontSize: 15)),
      step(t('kbStep1'), enabled, () { closeSheet(); _kbChannel.invokeMethod('openSettings'); }),
      step(t('kbStep2'), current, () { closeSheet(); _kbChannel.invokeMethod('pick'); }),
    ]));
  }

  void _openWispr() {
    setState(() => keyboard = true);
    focus.unfocus();
    Future.delayed(const Duration(milliseconds: 120), () {
      if (!mounted) return;
      focus.requestFocus();
      SystemChannels.textInput.invokeMethod('TextInput.show');
    });
  }

  void _toggleKeyboard() {
    setState(() => keyboard = !keyboard);
    focus.unfocus();
    Future.delayed(const Duration(milliseconds: 120), () => focus.requestFocus());
  }

  Future<void> _mic() async {
    await interrupt();
    if (voice.listening) { await voice.stopListening(); return; }
    final ok = await voice.listen(speechLocale, onResult: (text, done) {
      input.text = text;
      if (done) { input.clear(); lastText = ''; setMood(Mood.idle); userSays(text); }
    }, onEnd: () { if (mood == Mood.listening) setMood(Mood.idle); });
    if (ok) setMood(Mood.listening);
  }

  // ---------- the person's own Gemini key (GitHub test builds) ----------
  /// Ask for the key. Returns true when a key is saved.
  Future<bool> _askKey({bool rejected = false}) async {
    final field = TextEditingController();
    final hadKey = !Api.needsKey;
    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        final ok = looksLikeKey(field.text);
        return AlertDialog(
          title: Text(t('keyTitle')),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (rejected) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(t('keyRejected'), style: const TextStyle(color: Colors.red))),
            Text(t('keyWhy'), style: const TextStyle(color: Colors.black54)),
            const SizedBox(height: 12),
            TextField(
              controller: field,
              autofocus: true,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                hintText: t('keyHint'),
                border: const OutlineInputBorder(),
                errorText: field.text.isNotEmpty && !ok ? t('keyBadFormat') : null,
              ),
              onChanged: (_) => set(() {}),
            ),
          ]),
          actions: [
            if (hadKey) TextButton(onPressed: () => Navigator.of(ctx).pop('clear'), child: Text(t('keyClear'))),
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(t('cancel'))),
            FilledButton(onPressed: ok ? () => Navigator.of(ctx).pop('save') : null, child: Text(t('keySave'))),
          ],
        );
      }),
    );
    final typed = field.text;
    if (!mounted) return false;
    if (result == 'save') {
      await Api.saveKey(typed);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('keySaved'))));
    } else if (result == 'clear') {
      await Api.clearKey();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('keyRemoved'))));
    }
    if (mounted) setState(() {});
    return !Api.needsKey;
  }

  Future<void> _start() async {
    if (Api.needsKey && !await _askKey()) return;
    if (!mounted) return;
    setState(() => started = true);
    session!.lang = lang;
    focus.requestFocus();
    send('[app: the person opened Fillyyy; greet them in ${lang == 'hi' ? 'Hindi' : 'English'} and ask what form they need help with]', hidden: true);
  }

  // ---------- layout ----------
  @override
  Widget build(BuildContext context) {
    if (session == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (!started) return _startScreen();
    final s = session!;
    final status = autoSend?.isActive == true ? t('sending') : t(mood.name);
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6FB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        titleSpacing: 12,
        title: const _Brand(),
        actions: [
          _langToggle(),
          IconButton(onPressed: _restart, icon: const Icon(Icons.refresh), tooltip: 'Start again', visualDensity: VisualDensity.compact),
          _menu(),
        ],
      ),
      body: Column(children: [
        Container(
          margin: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: const [BoxShadow(color: Color(0x1A312E81), blurRadius: 18, offset: Offset(0, 6))]),
          child: s.form == null || formImage == null
              ? Padding(padding: const EdgeInsets.all(10), child: Row(children: [const Icon(Icons.edit_document, color: indigo), const SizedBox(width: 10), Expanded(child: Text(t('noForm'), style: const TextStyle(color: Colors.black54))), const SizedBox(width: 8), FilledButton.tonalIcon(onPressed: _scanButton, icon: const Icon(Icons.photo_camera), label: Text(t('scanForm')))]))
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  formView(maxHeight: MediaQuery.of(context).size.height * 0.3, highlight: highlightId),
                  Row(children: [
                    Expanded(child: Padding(padding: const EdgeInsets.fromLTRB(4, 6, 4, 0), child: Text(s.form!.title.of(lang), style: const TextStyle(fontWeight: FontWeight.w700)))),
                    IconButton(tooltip: t('scanForm'), visualDensity: VisualDensity.compact, onPressed: _scanButton, icon: const Icon(Icons.photo_camera, color: indigo)),
                  ]),
                ]),
        ),
        Expanded(
          child: ListView.builder(
            controller: chatScroll,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            itemCount: msgs.length + (busy ? 1 : 0),
            itemBuilder: (ctx, i) => i == msgs.length ? const _Bubble(Msg('fillyyy', '…')) : _Bubble(msgs[i]),
          ),
        ),
        if (panelBody != null) _panel(),
        Container(
          color: Colors.white,
          padding: EdgeInsets.fromLTRB(10, 6, 10, 10 + MediaQuery.of(context).padding.bottom),
          child: Column(children: [
            // Wispr Flow shows its own button only while the phone keyboard is up. When the keyboard
            // is down, this one tap brings it (and with it the Wispr button) back.
            if (MediaQuery.of(context).viewInsets.bottom == 0 && !sheetOpen)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: FilledButton.tonalIcon(
                  onPressed: _openWispr,
                  icon: const Icon(Icons.graphic_eq),
                  label: Text(t('wisprTap'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  style: FilledButton.styleFrom(minimumSize: const Size(double.infinity, 46), backgroundColor: const Color(0xFFEDE7FF), foregroundColor: const Color(0xFF4338CA)),
                ),
              )
            else if (mood != Mood.idle || autoSend?.isActive == true)
              Text(status, style: const TextStyle(fontSize: 13, color: Colors.black54)),
            const SizedBox(height: 6),
            Row(children: [
              _Orb(mood: mood, onTap: _mic),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: input,
                  focusNode: focus,
                  autofocus: true,
                  minLines: 1,
                  maxLines: 3,
                  keyboardType: keyboard ? TextInputType.text : TextInputType.none,
                  showCursor: true,
                  textInputAction: TextInputAction.send,
                  onChanged: _onChanged,
                  onSubmitted: (_) => _submit(),
                  style: const TextStyle(fontSize: 17),
                  decoration: InputDecoration(
                    hintText: t('placeholder'),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(28)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(onPressed: _submit, icon: const Icon(Icons.send), style: IconButton.styleFrom(backgroundColor: indigo, minimumSize: const Size(48, 48))),
            ]),
          ]),
        ),
      ]),
    );
  }

  // The less-used controls, so the top bar stays uncluttered
  Widget _menu() {
    PopupMenuItem<String> item(String value, IconData icon, String label) => PopupMenuItem(
          value: value,
          child: Row(children: [Icon(icon, color: indigo), const SizedBox(width: 12), Text(label)]),
        );
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert),
      onCanceled: raiseKeyboard,
      onSelected: (v) {
        switch (v) {
          case 'key':
            _askKey();
          case 'fillyyyKeyboard':
            _keyboardSetup();
          case 'voice':
            setState(() => voice.aiVoice = !voice.aiVoice);
            raiseKeyboard();
          case 'showHide':
            _toggleKeyboard();
        }
      },
      itemBuilder: (_) => [
        if (Platform.isAndroid) item('fillyyyKeyboard', Icons.keyboard_alt_outlined, t('kbTitle')),
        item('showHide', keyboard ? Icons.keyboard_hide : Icons.keyboard, t(keyboard ? 'kbHide' : 'kbShow')),
        item('voice', voice.aiVoice ? Icons.check_box : Icons.check_box_outline_blank, t('aiVoice')),
        if (Api.canChangeKey) item('key', Icons.key, t('keyButton')),
      ],
    );
  }

  Widget _langToggle() => SegmentedButton<String>(
        showSelectedIcon: false,
        style: const ButtonStyle(visualDensity: VisualDensity.compact),
        segments: const [ButtonSegment(value: 'en', label: Text('EN')), ButtonSegment(value: 'hi', label: Text('हिं'))],
        selected: {lang},
        onSelectionChanged: (v) => setLang(v.first),
      );

  Widget _startScreen() => Scaffold(
        body: Container(
          decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFFDFE3FF), Color(0xFFF5F6FB), Color(0xFFFFF0C9)])),
          child: SafeArea(child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: Column(children: [
            const _Logo(size: 84),
            const SizedBox(height: 14),
            const Text('Fillyyy', style: TextStyle(fontSize: 40, fontWeight: FontWeight.w800, letterSpacing: -1.5)),
            const SizedBox(height: 6),
            Text(t('tagline'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: Color(0xFF27304A))),
            const SizedBox(height: 22),
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [ButtonSegment(value: 'en', label: Text('English')), ButtonSegment(value: 'hi', label: Text('हिन्दी'))],
              selected: {lang},
              onSelectionChanged: (v) => setState(() => lang = v.first),
            ),
            const SizedBox(height: 20),
            SizedBox(width: double.infinity, height: 58, child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: indigo, textStyle: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
              onPressed: _start, icon: const Icon(Icons.mic), label: Text(t('start')),
            )),
            if (Api.canChangeKey) TextButton.icon(onPressed: _askKey, icon: const Icon(Icons.key, size: 18), label: Text(t('keyButton'))),
            const SizedBox(height: 16),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.verified_user, color: green, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text(t('privacy'), style: const TextStyle(color: Colors.black54, fontSize: 13))),
            ]),
          ]))),
        ),
      ));
}

// ---------- small widgets ----------
class _Logo extends StatelessWidget {
  final double size;
  const _Logo({this.size = 36});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.28),
          gradient: const LinearGradient(colors: [Color(0xFF6366F1), indigoDark], begin: Alignment.topLeft, end: Alignment.bottomRight),
          boxShadow: const [BoxShadow(color: Color(0x5E4F46E5), blurRadius: 14, offset: Offset(0, 6))],
        ),
        child: Icon(Icons.record_voice_over, color: Colors.white, size: size * 0.55),
      );
}

class _Brand extends StatelessWidget {
  const _Brand();
  @override
  Widget build(BuildContext context) => const Row(mainAxisSize: MainAxisSize.min, children: [
        _Logo(size: 32),
        SizedBox(width: 8),
        Flexible(child: Text('Fillyyy', maxLines: 1, overflow: TextOverflow.fade, softWrap: false, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 22, letterSpacing: -1))),
      ]);
}

class _Orb extends StatelessWidget {
  final Mood mood;
  final VoidCallback onTap;
  const _Orb({required this.mood, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final colors = switch (mood) {
      Mood.thinking => const [Color(0xFF6366F1), indigoDark],
      Mood.listening => const [Color(0xFF34D399), green],
      _ => const [Color(0xFFFBBF24), Color(0xFFF97316)],
    };
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(colors: colors),
          boxShadow: [BoxShadow(color: colors.last.withValues(alpha: mood == Mood.idle ? 0.3 : 0.6), blurRadius: mood == Mood.idle ? 10 : 22, spreadRadius: mood == Mood.idle ? 0 : 3)],
        ),
        child: mood == Mood.thinking
            ? const Padding(padding: EdgeInsets.all(14), child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white))
            : Icon(mood == Mood.speaking ? Icons.graphic_eq : Icons.mic, color: Colors.white),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final Msg m;
  const _Bubble(this.m);
  @override
  Widget build(BuildContext context) {
    final you = m.who == 'you', app = m.who == 'app', err = m.who == 'err';
    final align = you ? Alignment.centerRight : (app || err ? Alignment.center : Alignment.centerLeft);
    final bg = you ? indigo : app ? const Color(0xFFEEF0FF) : err ? const Color(0xFFFEE2E2) : Colors.white;
    final fg = you ? Colors.white : app ? indigoDark : err ? Colors.red.shade800 : const Color(0xFF0B1220);
    return Align(
      alignment: align,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.82),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: app ? 6 : 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(18),
          border: m.who == 'fillyyy' ? Border.all(color: const Color(0xFFE3E6F0)) : null,
        ),
        child: Text(m.text, style: TextStyle(color: fg, fontSize: app ? 13 : 16.5, height: 1.35)),
      ),
    );
  }
}
