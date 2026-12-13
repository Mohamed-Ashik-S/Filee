// The Filly screen: one conversation. The form fills live at the top, the chat is in the middle,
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
import 'form_painter.dart' hide ink;
import 'key_store.dart';
import 'logo.dart';
import 'reading_view.dart';
import 'fetch_view.dart';
import 'format.dart';
import 'models.dart';
import 'offline_button.dart';
import 'online_forms.dart';
import 'photo_guide.dart';
import 'say.dart';
import 'scan.dart';
import 'script_lang.dart';
import 'strings.dart';
import 'theme.dart';
import 'voice.dart';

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
  /// Forms that can be fetched from the internet (online_forms.dart)
  List<OnlineForm> onlineForms = const [];
  /// The form being fetched from the internet, shown with the search animation
  OnlineForm? fetching;
  bool fetchDone = false;
  ui.Image? formImage;
  String? highlightId;
  /// The photo being read, shown with the reading screen until the form comes back
  Uint8List? readingPhoto;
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
  /// The language of Filly's last reply when it is neither Hindi nor English (ta-IN, bn-IN...);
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
    final online = await loadOnlineForms();
    setState(() { onlineForms = online; session = Session(forms)..lang = lang; });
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
  }

  /// After our number keypad closes, focus alone does not bring the phone keyboard (and with it the
  /// Wispr Flow button) back, so ask for it. Anywhere else, a keyboard the person closed stays closed.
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
    focus.requestFocus();
  }

  Widget _panel() => Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.5),
        margin: const EdgeInsets.fromLTRB(8, 0, 8, 6),
        decoration: const BoxDecoration(borderRadius: BorderRadius.all(Radius.circular(28)), boxShadow: [BoxShadow(color: Color(0x1A141432), blurRadius: 30, offset: Offset(0, -10))]),
        child: AuroraBorder(
          radius: BorderRadius.circular(28),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 10, 10, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Expanded(child: Text(panelTitle, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: ink))),
                IconButton(onPressed: () { final d = panelDismiss; closeSheet(); d?.call(); }, icon: const Icon(Icons.close, size: 20), style: IconButton.styleFrom(backgroundColor: surface, foregroundColor: muted)),
              ]),
              const SizedBox(height: 8),
              Padding(padding: const EdgeInsets.only(right: 6), child: panelBody!(context)),
            ]),
          ),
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
          Text(title, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: ink)),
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
  Future<void> findFormOnline(String name) async {
    // A form we know: download the official PDF and open it, without waiting here (the turn ends,
    // and the app tells the agent when the form is open)
    final known = matchOnline(name, onlineForms);
    if (known != null) { session!.awaiting = const Awaiting('fetch'); unawaited(_fetchKnown(known)); return; }
    openPanel(t('searchTitle'), (ctx) => Row(children: [const CircularProgressIndicator(), const SizedBox(width: 14), Expanded(child: Text(t('searching')))]));
    final links = await api.searchForm(name);
    if (!mounted || session!.awaiting?.kind != 'search') return;
    // Not a form we can download: say so plainly, and how to bring it back
    final line = t('searchFailed');
    addMsg('fillyyy', line);
    sayAloud([line]);
    void open(String url) => _kbChannel.invokeMethod('openUrl', url);
    openPanel(t('searchTitle'), (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(t('searchWhy'), style: const TextStyle(color: muted, fontSize: 15)),
      const SizedBox(height: 10),
      for (final l in links)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: OutlinedButton.icon(onPressed: () => open(l.url), icon: const Icon(Icons.open_in_new, color: teal), label: Text(l.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
        ),
      OutlinedButton.icon(onPressed: () => open(Uri.https('www.google.com', '/search', {'q': '$name blank form pdf'}).toString()), icon: const Icon(Icons.search, color: teal), label: Text(t('searchGoogle'))),
      const SizedBox(height: 8),
      FilledButton.icon(onPressed: _gotTheForm, icon: const Icon(Icons.file_open_outlined), label: Text(t('gotForm'))),
      const SizedBox(height: 8),
      OutlinedButton.icon(onPressed: () { closeSheet(); session!.awaiting = null; _photo(ImageSource.gallery); }, icon: const Icon(Icons.image, color: teal), label: Text(t('choosePhoto'))),
    ]), onDismiss: () { if (session!.awaiting?.kind == 'search') session!.awaiting = null; });
  }

  /// "idbi.bank.in": the website a form comes from, as shown while fetching it
  String _site(OnlineForm f) => Uri.parse(f.url).host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');

  Future<void> _fetchKnown(OnlineForm f) async {
    focus.unfocus(); // the keyboard would cover the steps
    setState(() { fetching = f; fetchDone = false; });
    // The search screen stays up for all its steps, even when the download is quicker
    final minimum = Future.delayed(FetchView.stepTime * 4);
    final pdf = await downloadPdf(f.url);
    final page = pdf == null ? null : await FormFiles.render(pdf, f.pages);
    await minimum;
    if (!mounted) return;
    if (session!.awaiting?.kind != 'fetch') { setState(() => fetching = null); return; } // the person moved on
    if (page != null) {
      setState(() => fetchDone = true);
      await Future.delayed(const Duration(milliseconds: 600));
      if (!mounted) return;
    }
    setState(() => fetching = null);
    if (page == null) { _fetchFailed(f); return; }
    if (page.sha256 == f.sha256) {
      await _openFetched(f.toForm(page.image), '[app: "${f.title.en}" was downloaded from ${f.source.en} and is open; ask the first question]');
    } else {
      // The website changed the file, so the hand-made positions may not fit: read it like a photo
      await _readFormImage(page.image);
    }
  }

  /// The download did not work: the link, short steps, and a way back with the file
  void _fetchFailed(OnlineForm f) {
    session!.awaiting = const Awaiting('search');
    final line = t('fetchFailed');
    addMsg('fillyyy', line);
    sayAloud([line]);
    openPanel(f.title.of(lang), (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(t('fetchFrom').replaceAll('{source}', f.source.of(lang)), style: const TextStyle(color: muted, fontSize: 15)),
      const SizedBox(height: 10),
      for (var i = 0; i < f.steps.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(radius: 12, backgroundColor: mint, child: Text('${i + 1}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: teal))),
            const SizedBox(width: 10),
            Expanded(child: Text(f.steps[i].of(lang), style: const TextStyle(fontSize: 15, height: 1.3))),
          ]),
        ),
      const SizedBox(height: 4),
      OutlinedButton.icon(onPressed: () => _kbChannel.invokeMethod('openUrl', f.page), icon: const Icon(Icons.open_in_new, color: teal), label: Text(t('openForm'))),
      const SizedBox(height: 8),
      FilledButton.icon(onPressed: _gotTheForm, icon: const Icon(Icons.file_open_outlined), label: Text(t('gotForm'))),
      TextButton(onPressed: () { closeSheet(); session!.awaiting = null; _photo(ImageSource.camera); }, child: Text(t('photoInstead'))),
    ]), onDismiss: () { if (session!.awaiting?.kind == 'search') session!.awaiting = null; });
  }

  /// "I've got the form": a PDF or picture from the phone (usually Downloads)
  Future<void> _gotTheForm() async {
    final file = await FormFiles.pick();
    if (file == null || !mounted) return; // nothing chosen: the panel stays open
    if (!file.pdf) { closeSheet(); session!.awaiting = null; await _readFormImage(file.bytes); return; }
    var page = await FormFiles.render(file.bytes, const [1]);
    if (!mounted) return;
    if (page == null) { addMsg('err', t('fileUnreadable')); return; }
    closeSheet();
    session!.awaiting = null;
    final known = onlineForms.where((f) => f.sha256 == page!.sha256).firstOrNull;
    if (known == null) { await _readFormImage(page.image); return; }
    if (known.pages.length > 1 || known.pages.first != 1) page = await FormFiles.render(file.bytes, known.pages) ?? page;
    await _openFetched(known.toForm(page.image), '[app: the person chose "${known.title.en}" from their phone and it is open; ask the first question]');
  }

  Future<void> _openFetched(FormDef form, String note) async {
    session!.awaiting = null;
    openFormIn(session!, form);
    await openForm(form);
    send(note, hidden: true);
  }

  @override
  Future<void> requestPhoto() async {
    openPanel(t('photoTitle'), (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PhotoGuide(lang),
      const SizedBox(height: 10),
      Row(children: [
        const Icon(Icons.library_add_outlined, size: 18, color: teal),
        const SizedBox(width: 8),
        Expanded(child: Text(t('morePages'), style: const TextStyle(color: muted, fontSize: 14))),
      ]),
      const SizedBox(height: 12),
      FilledButton.icon(onPressed: () { closeSheet(); _photo(ImageSource.camera); }, icon: const Icon(Icons.photo_camera), label: Text(t('takePhoto'))),
      const SizedBox(height: 8),
      OutlinedButton.icon(onPressed: () { closeSheet(); _photo(ImageSource.gallery); }, icon: const Icon(Icons.image), label: Text(t('choosePhoto'))),
      TextButton(onPressed: () => userSays(t('noFormCopy')), child: Text(t('noFormCopy'))),
    ]), onDismiss: () {
      // Closing the photo screen is not "I don't have the form": the agent is not told, and waits
      // for the person to speak
      if (session!.awaiting?.kind == 'photo') session!.awaiting = null;
    });
    pendingSpeech.add(photoSay[lang] ?? photoSay['en']!);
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
      Text(t('typeWhy'), style: const TextStyle(color: muted, fontSize: 15)),
      const SizedBox(height: 12),
      TextField(
        controller: ctl,
        autofocus: true,
        keyboardType: numeric ? TextInputType.number : (f.type == 'email' ? TextInputType.emailAddress : TextInputType.text),
        textCapitalization: f.type == 'ifsc' || f.type == 'pan' ? TextCapitalization.characters : TextCapitalization.none,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: 2),
        decoration: InputDecoration(
          filled: true,
          fillColor: surface,
          prefixIcon: const Icon(Icons.lock_outline, color: teal, size: 20),
          suffixIcon: const SizedBox(width: 20),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: teal, width: 2)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: teal, width: 2)),
        ),
        onSubmitted: (_) => done(set),
      ),
      if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err, style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w600))),
      if (f.help != null)
        Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: lavender, borderRadius: BorderRadius.circular(16)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.help_outline, color: Color(0xFF6B55B8), size: 22),
            const SizedBox(width: 10),
            Expanded(child: Text(f.help!.of(lang), style: const TextStyle(color: muted, fontSize: 14))),
          ]),
        ),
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
          width: double.infinity,
          decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: line)),
          child: Column(children: [
            Text(f.label.of(lang), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: muted)),
            const SizedBox(height: 4),
            Text(localValue(f, session!.answers[f.id], lang), textAlign: TextAlign.center, style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: ink, letterSpacing: 1)),
          ]),
        ),
      Row(children: [
        Expanded(child: OutlinedButton(onPressed: () { closeSheet(); userSays(lang == 'hi' ? 'नहीं' : 'no'); }, child: Text(t('no')))),
        const SizedBox(width: 10),
        Expanded(child: FilledButton(style: FilledButton.styleFrom(backgroundColor: green), onPressed: () { closeSheet(); userSays(lang == 'hi' ? 'हाँ' : 'yes'); }, child: Text(t('yes')))),
      ]),
    ]));
    pendingSpeech.add(fields.map((f) => spokenSentence(f, session!.answers[f.id] ?? '', lang)).join(' '));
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

  /// Keep the app in step with the language Filly just replied in (read from the reply's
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
            decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(14)),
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
    if (bytes == null) { session!.awaiting = null; return; } // backed out of the camera: wait for the person
    closeSheet();
    await _readFormImage(bytes);
  }

  /// Read a picture of a blank form (a photo, a picked image or a PDF page) and open it
  Future<void> _readFormImage(Uint8List bytes) async {
    setState(() => readingPhoto = bytes);
    sayAloud([t('reading')]);
    try {
      final out = await api.extract(bytes);
      if (mounted) setState(() => readingPhoto = null);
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
      if (mounted) setState(() => readingPhoto = null);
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
                'skill': buildSkill(s.form, lang, s.formLang),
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
    if (!failed) {
      // A keypad the app opened by itself gets its own words, so voice and screen say the same
      final keypadOpened = await _enforceNextStep(spoken.join(' '));
      if (keypadOpened) spoken = [];
    }
    // Never end a turn in silence: if the model said nothing, the app says the next step itself
    if (spoken.isEmpty) {
      final line = silentTurnLine(s);
      final said = line.field != null ? t(line.key).replaceAll('{field}', line.field!.label.of(lang)) : t(line.key);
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
  /// A typed field the reply asks for aloud gets its keypad (askedTypedField), else the fixed rule.
  Future<bool> _enforceNextStep(String said) async {
    final s = session!;
    if (s.form == null || s.awaiting != null || anyOpen) return false;
    if (s.unconfirmed.isNotEmpty) {
      final ids = s.unconfirmed.toList();
      s.awaiting = Awaiting('confirm', ids);
      await showConfirm(ids.map((id) => s.form!.fields.firstWhere((f) => f.id == id)).toList());
      _addUserContent('[app: the app is showing ${ids.join(', ')} for the person to confirm]');
      return false;
    }
    final f = askedTypedField(s, said) ?? nextTypedField(s);
    if (f != null) {
      s.awaiting = Awaiting('typing', [f.id]);
      await openKeypad(f);
      _addUserContent('[app: the keypad is open for ${f.id}]');
      return true;
    }
    return false;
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
      if (k == 'typing' || k == 'photo' || k == 'search' || k == 'fetch') session!.awaiting = null;
    }
    if (!hidden) addMsg('you', tx);
    _addUserContent(hidden ? tx : prepareUserMessage(session!, tx));
    runAgent();
  }

  void userSays(String text) { interrupt(); send(text); }

  // ---------- input: Wispr Flow types into the box; we send by ourselves when it stops ----------
  void _onChanged(String v) {
    autoSend?.cancel();
    if (mood == Mood.speaking) interrupt(); // talking over Filly stops it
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
    focus.requestFocus();
  }

  // ---------- the Filly keyboard (android FillyyyKeyboard.kt) ----------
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
    final hello = t('greeting');
    session!.contents.add({'role': 'user', 'parts': [{'text': '[app: the person opened Filly]'}]});
    session!.contents.add({'role': 'model', 'parts': [{'text': hello}]});
    addMsg('fillyyy', hello);
    sayAloud([hello]);
  }

  // ---------- layout ----------
  @override
  Widget build(BuildContext context) {
    if (session == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (!started) return _startScreen();
    final status = autoSend?.isActive == true ? t('sending') : t(mood.name);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: const Border(bottom: BorderSide(color: line)),
        titleSpacing: 14,
        title: const _Brand(),
        actions: [
          _offlineButton(compact: true),
          _langToggle(),
          IconButton(onPressed: _restart, icon: const Icon(Icons.refresh, color: muted), tooltip: 'Start again', visualDensity: VisualDensity.compact),
          _menu(),
        ],
      ),
      body: Column(children: [
        if (readingPhoto != null)
          Expanded(
            child: ReadingView(
              photo: readingPhoto!,
              title: t('readTitle'),
              subtitle: t('readTime'),
              steps: [t('readStep1'), t('readStep2'), t('readStep3'), t('readStep4')],
            ),
          ),
        if (fetching != null && readingPhoto == null)
          Expanded(
            child: FetchView(
              title: t('fetchTitle'),
              subtitle: fetching!.title.of(lang),
              site: _site(fetching!),
              steps: [t('fetchStep1'), t('fetchStep2').replaceAll('{source}', _site(fetching!)), t('fetchStep3'), t('fetchStep4')],
              finished: fetchDone,
            ),
          ),
        if (readingPhoto == null && fetching == null) _formCard(),
        if (readingPhoto == null && fetching == null) Expanded(
          child: ListView.builder(
            controller: chatScroll,
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            itemCount: msgs.length + (busy ? 1 : 0),
            itemBuilder: (ctx, i) => i == msgs.length ? const _Bubble(Msg('fillyyy', '…')) : _Bubble(msgs[i]),
          ),
        ),
        if (panelBody != null) _panel(),
        Container(
          decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: line))),
          padding: EdgeInsets.fromLTRB(12, 8, 12, 10 + MediaQuery.of(context).padding.bottom),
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
                  style: FilledButton.styleFrom(minimumSize: const Size(double.infinity, 48)),
                ),
              )
            else if (mood != Mood.idle || autoSend?.isActive == true)
              Text(status, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: teal)),
            const SizedBox(height: 8),
            Row(children: [
              _Orb(mood: mood, onTap: _mic),
              const SizedBox(width: 8),
              Expanded(
                child: AuroraBorder(
                  radius: BorderRadius.circular(28),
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
                    style: const TextStyle(fontSize: 17, color: ink),
                    decoration: InputDecoration(
                      hintText: t('placeholder'),
                      hintStyle: const TextStyle(color: muted),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                      border: InputBorder.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(onPressed: _submit, icon: const Icon(Icons.send), style: IconButton.styleFrom(backgroundColor: teal, foregroundColor: Colors.white, minimumSize: const Size(52, 52))),
            ]),
          ]),
        ),
      ]),
    );
  }

  /// The form at the top: a mint card with its name, how far along it is, and the real form image
  Widget _formCard() {
    final s = session!;
    final open = s.form != null && formImage != null;
    final all = open ? needed(s) : const <FieldDef>[];
    final done = all.where((f) => (s.answers[f.id] ?? '').isNotEmpty).length;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: mint, borderRadius: BorderRadius.circular(24)),
      child: !open
          ? Row(children: [
              const Icon(Icons.description_outlined, color: teal),
              const SizedBox(width: 10),
              Expanded(child: Text(t('noForm'), style: const TextStyle(color: muted))),
              const SizedBox(width: 8),
              FilledButton.icon(onPressed: _scanButton, icon: const Icon(Icons.photo_camera_outlined), label: Text(t('scanForm'))),
            ])
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text(s.form!.title.of(lang), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: ink))),
                Text(t('filledCount').replaceAll('{done}', '$done').replaceAll('{total}', '${all.length}'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: muted)),
                const SizedBox(width: 4),
                SizedBox(height: 28, width: 32, child: IconButton(padding: EdgeInsets.zero, tooltip: t('scanForm'), onPressed: _scanButton, icon: const Icon(Icons.photo_camera_outlined, color: teal, size: 22))),
              ]),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(value: all.isEmpty ? 0 : done / all.length, minHeight: 6, backgroundColor: const Color(0x14000000), color: teal),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                child: Center(child: formView(maxHeight: MediaQuery.of(context).size.height * 0.27, highlight: highlightId)),
              ),
            ]),
    );
  }

  // The less-used controls, so the top bar stays uncluttered
  Widget _menu() {
    PopupMenuItem<String> item(String value, IconData icon, String label) => PopupMenuItem(
          value: value,
          child: Row(children: [Icon(icon, color: teal), const SizedBox(width: 12), Text(label)]),
        );
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert),
      onSelected: (v) {
        switch (v) {
          case 'key':
            _askKey();
          case 'fillyyyKeyboard':
            _keyboardSetup();
          case 'voice':
            setState(() => voice.aiVoice = !voice.aiVoice);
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

  // Switches to the on-device app; anything being said or heard stops first
  Widget _offlineButton({bool compact = false}) => OfflineButton(lang: lang, beforeOpen: interrupt, compact: compact);

  Widget _langToggle() {
    Widget side(String code, String label) => GestureDetector(
          onTap: () => setLang(code),
          child: Container(
            constraints: const BoxConstraints(minWidth: 44),
            height: 34,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(color: lang == code ? ink : Colors.transparent, borderRadius: BorderRadius.circular(99)),
            child: Text(label, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: lang == code ? Colors.white : muted)),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(99), border: Border.all(color: line)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [side('en', 'EN'), side('hi', 'हिं')]),
    );
  }

  Widget _startScreen() {
    Widget tile(Color bg, Color fg, IconData icon, String text) => Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(22)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: fg, size: 22),
            const SizedBox(height: 6),
            Text(text, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15, height: 1.25, color: ink)),
          ]),
        );
    Widget language(String code, String label) => Expanded(
          child: OutlinedButton(
            onPressed: () => setState(() => lang = code),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 58),
              backgroundColor: lang == code ? surface : Colors.white,
              side: BorderSide(color: lang == code ? ink : line, width: lang == code ? 2 : 1.5),
              textStyle: const TextStyle(fontFamily: 'Outfit', fontSize: 18, fontWeight: FontWeight.w600),
            ),
            child: Text(label),
          ),
        );
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const _Logo(size: 44),
              const SizedBox(width: 12),
              const Expanded(child: Text('Filly', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -1, color: ink))),
              _offlineButton(),
              // Settings: the Gemini API key lives here, out of the way
              if (Api.canChangeKey) IconButton(tooltip: t('keyButton'), onPressed: _askKey, icon: const Icon(Icons.settings_outlined, color: muted)),
            ]),
            const SizedBox(height: 18),
            Text(t('tagline'), style: const TextStyle(fontSize: 28, height: 1.2, fontWeight: FontWeight.w700, color: ink)),
            const SizedBox(height: 18),
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: mint, borderRadius: BorderRadius.circular(22)),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      const Icon(Icons.graphic_eq, color: teal, size: 56),
                      const SizedBox(height: 10),
                      Text(t('tileSpeak'), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: ink)),
                    ]),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(children: [
                    tile(peach, const Color(0xFFB4602F), Icons.lock_outline, t('tileNumbers')),
                    const SizedBox(height: 10),
                    tile(lavender, const Color(0xFF6B55B8), Icons.photo_camera_outlined, t('tilePhoto')),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 18),
            Row(children: [language('en', 'English'), const SizedBox(width: 10), language('hi', 'हिन्दी')]),
            const SizedBox(height: 14),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(double.infinity, 60)),
              onPressed: _start, icon: const Icon(Icons.mic_none), label: Text(t('start')),
            ),
            const SizedBox(height: 24),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.verified_user_outlined, color: teal, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text(t('privacy'), style: const TextStyle(color: muted, fontSize: 13))),
            ]),
          ]),
        ),
      ),
    );
  }
}

// ---------- small widgets ----------
class _Logo extends StatelessWidget {
  final double size;
  const _Logo({this.size = 36});
  @override
  Widget build(BuildContext context) => FillyLogo(size: size);
}

class _Brand extends StatelessWidget {
  const _Brand();
  @override
  Widget build(BuildContext context) => const Row(mainAxisSize: MainAxisSize.min, children: [
        _Logo(size: 32),
        SizedBox(width: 8),
        Flexible(child: Text('Filly', maxLines: 1, overflow: TextOverflow.fade, softWrap: false, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 21, letterSpacing: -0.5, color: ink))),
      ]);
}

class _Orb extends StatelessWidget {
  final Mood mood;
  final VoidCallback onTap;
  const _Orb({required this.mood, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final active = mood == Mood.listening || mood == Mood.speaking;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        width: 54,
        height: 54,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: aurora,
          boxShadow: [BoxShadow(color: const Color(0xFF8EB7FF).withValues(alpha: active ? 0.6 : 0.25), blurRadius: active ? 24 : 10, spreadRadius: active ? 4 : 0)],
        ),
        child: mood == Mood.thinking
            ? const Padding(padding: EdgeInsets.all(15), child: CircularProgressIndicator(strokeWidth: 3, color: onAurora))
            : Icon(mood == Mood.speaking ? Icons.graphic_eq : Icons.mic_none, color: onAurora),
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
    final width = MediaQuery.of(context).size.width;
    if (!you && !app && !err) {
      const radius = BorderRadius.only(topLeft: Radius.circular(20), topRight: Radius.circular(20), bottomRight: Radius.circular(20), bottomLeft: Radius.circular(6));
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Container(
            width: 30,
            height: 30,
            decoration: const BoxDecoration(shape: BoxShape.circle, gradient: aurora),
            child: const Icon(Icons.auto_awesome, size: 16, color: onAurora),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width * 0.76),
              child: AuroraBorder(
                radius: radius,
                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), child: Text(m.text, style: const TextStyle(color: ink, fontSize: 16.5, height: 1.35))),
              ),
            ),
          ),
        ]),
      );
    }
    final bg = you ? mint : app ? lavender : const Color(0xFFFEE2E2);
    final fg = err ? Colors.red.shade800 : ink;
    return Align(
      alignment: you ? Alignment.centerRight : Alignment.center,
      child: Container(
        constraints: BoxConstraints(maxWidth: width * 0.8),
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: app ? 6 : 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.only(topLeft: const Radius.circular(20), topRight: const Radius.circular(20), bottomLeft: const Radius.circular(20), bottomRight: Radius.circular(you ? 6 : 20)),
        ),
        child: Text(m.text, style: TextStyle(color: fg, fontSize: app ? 13 : 16.5, height: 1.35)),
      ),
    );
  }
}
