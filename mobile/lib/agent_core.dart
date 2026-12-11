// The agent's rules on the phone: a Dart port of public/js/agent-core.js.
// The model suggests, this code decides: every value is checked here, personal numbers are masked
// before anything leaves the phone, and finishing needs the person's confirmation.
import 'format.dart';
import 'models.dart';

// ---------- how each field is collected ----------
const _typedTypes = ['aadhaar', 'phone', 'ifsc', 'email'];
String inputMethod(FieldDef f) {
  if (f.input != null) return f.input!;
  if (_typedTypes.contains(f.type)) return 'type';
  if (RegExp('account', caseSensitive: false).hasMatch(f.id)) return 'type';
  if (f.type == 'choice') return 'choose';
  return 'voice';
}

bool isAuto(FormDef form, FieldDef f) =>
    f.derive != null && (f.derive!.as == 'today' || form.fields.any((g) => g.id == f.derive!.from));

String derivedValue(FieldDef f, Map<String, String> answers) {
  final d = f.derive;
  if (d == null) return '';
  if (d.as == 'today') return todayDdMmYyyy();
  final src = answers[d.from];
  if (src == null || src.isEmpty) return '';
  if (d.as == 'words') return amountInWords(src, bare: d.bare, rupees: d.rupees) ?? '';
  final age = ageFromDob(src);
  return age == null ? '' : '$age';
}

// ---------- what the agent is told about a form (no positions, no answers) ----------
Map<String, dynamic>? buildSkill(FormDef? form, String lang) {
  if (form == null) return null;
  return {
    'id': form.id,
    'title': form.title.of(lang),
    'uploaded': form.uploaded,
    'fields': form.fields.map((f) {
      final s = <String, dynamic>{'id': f.id, 'label': '${f.label.en}${f.label.hi.isNotEmpty && f.label.hi != f.label.en ? ' / ${f.label.hi}' : ''}', 'type': f.type};
      if (isAuto(form, f)) s['auto'] = true; else s['input'] = inputMethod(f);
      if (f.options != null) s['options'] = f.options!.map((o) => o.en).toList();
      if (f.help != null) s['help'] = f.help!.en;
      return s;
    }).toList(),
    'bring': form.bring.map((b) => b.en).toList(),
    'handSteps': form.handSteps.map((h) => h.text.en).toList(),
  };
}

List<Map<String, String>> buildCatalog(List<FormDef> forms) => forms
    .map((f) => {'id': f.id, 'title': '${f.title.en} / ${f.title.hi}', 'about': f.keywords.take(5).join(', ')})
    .toList();

// ---------- masking: personal numbers never leave the phone ----------
class Masker {
  final Map<String, String> map = {};
  final Map<String, int> _n = {};
  String _token(String kind, String value) {
    for (final e in map.entries) { if (e.value == value && e.key.startsWith('<${kind}_')) return e.key; }
    _n[kind] = (_n[kind] ?? 0) + 1;
    final k = '<${kind}_${_n[kind]}>';
    map[k] = value;
    return k;
  }

  String mask(String text) {
    var s = toAsciiDigits(text);
    s = s.replaceAllMapped(RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'), (m) => _token('EMAIL', m[0]!));
    s = s.replaceAllMapped(RegExp(r'\d(?:[ -]?\d){3,}'), (m) => _token('NUM', m[0]!.replaceAll(RegExp(r'[ -]'), '')));
    return s;
  }

  String unmask(String value) => value.replaceAllMapped(RegExp(r'<(NUM|EMAIL)_\d+>'), (m) => map[m[0]!] ?? m[0]!);
}

class Awaiting {
  final String kind; // typing, confirm, review, photo
  final List<String> ids;
  const Awaiting(this.kind, [this.ids = const []]);
}

// ---------- the session (one person, one form) ----------
class Session {
  final List<FormDef> library;
  FormDef? form;
  Map<String, String> answers = {};
  final Set<String> typed = {}, confirmed = {}, unconfirmed = {}, skipped = {};
  String review = 'not shown';
  Awaiting? awaiting;
  final List<Map<String, dynamic>> contents = [];
  final Masker masker = Masker();
  final List<String> heard = [];
  String lang = 'en';
  Session(this.library);
}

void openFormIn(Session s, FormDef form) {
  s.form = form;
  s.answers = {};
  s.typed.clear(); s.confirmed.clear(); s.unconfirmed.clear(); s.skipped.clear();
  s.review = 'not shown';
  s.awaiting = null;
  for (final f in form.fields) { if (f.derive?.as == 'today') s.answers[f.id] = todayDdMmYyyy(); }
}

void _recomputeDerived(Session s, String changedId) {
  for (final f in s.form!.fields) {
    if (f.derive?.from == changedId) {
      final v = derivedValue(f, s.answers);
      if (v.isNotEmpty) s.answers[f.id] = v; else s.answers.remove(f.id);
    }
  }
}

List<FieldDef> needed(Session s) => s.form == null ? [] : s.form!.fields.where((f) => !isAuto(s.form!, f) && !s.skipped.contains(f.id)).toList();
List<FieldDef> missing(Session s) => needed(s).where((f) => (s.answers[f.id] ?? '').isEmpty).toList();

Map<String, dynamic>? stateSummary(Session s) {
  if (s.form == null) return null;
  final aw = s.awaiting;
  return {
    'filled': needed(s).where((f) => (s.answers[f.id] ?? '').isNotEmpty).map((f) => f.id).toList(),
    'missing': missing(s).map((f) => f.id).toList(),
    'skipped': s.skipped.toList(),
    'unconfirmed': s.unconfirmed.toList(),
    'awaiting': aw == null ? null : '${aw.kind}${aw.ids.isNotEmpty ? ' (${aw.ids.join(', ')})' : ''}',
    'review': s.review,
  };
}

// ---------- checks ----------
const _reasons = {
  'errEmpty': 'the value is empty', 'errDate': 'not a valid date', 'errFuture': 'a date of birth cannot be in the future',
  'errPhone': 'a mobile number has 10 digits and starts with 6, 7, 8 or 9', 'errAadhaar': 'an Aadhaar number has 12 digits',
  'errPincode': 'a PIN code has 6 digits', 'errEmail': 'not a valid email address', 'errIfsc': 'an IFSC code has 11 characters, like SBIN0001234',
  'errNumber': 'not a valid number', 'errName': 'not a valid name', 'errChoice': 'not one of the options',
};
/// Short reasons shown to the person on the keypad
const reasonsHi = {
  'errEmpty': 'कुछ भी नहीं लिखा गया', 'errDate': 'तारीख सही नहीं है', 'errPhone': 'मोबाइल नंबर 10 अंकों का होता है',
  'errAadhaar': 'आधार नंबर 12 अंकों का होता है', 'errPincode': 'पिन कोड 6 अंकों का होता है', 'errEmail': 'ईमेल सही नहीं है',
  'errIfsc': 'IFSC कोड 11 अक्षरों का होता है, जैसे SBIN0001234', 'errNumber': 'नंबर सही नहीं है', 'account': 'खाता नंबर 9 से 18 अंकों का होता है',
};

String _norm(String s) => toAsciiDigits(s).toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}\s]', unicode: true), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

// ---------- Hindi in English letters (only to check a name sounds like what was said) ----------
const _cons = {
  'क': 'k', 'ख': 'kh', 'ग': 'g', 'घ': 'gh', 'ङ': 'n', 'च': 'ch', 'छ': 'chh', 'ज': 'j', 'झ': 'jh', 'ञ': 'n', 'ट': 't', 'ठ': 'th', 'ड': 'd', 'ढ': 'dh', 'ण': 'n',
  'त': 't', 'थ': 'th', 'द': 'd', 'ध': 'dh', 'न': 'n', 'प': 'p', 'फ': 'ph', 'ब': 'b', 'भ': 'bh', 'म': 'm', 'य': 'y', 'र': 'r', 'ल': 'l', 'व': 'v', 'श': 'sh', 'ष': 'sh', 'स': 's', 'ह': 'h', 'ळ': 'l',
};
const _vow = {
  'अ': 'a', 'आ': 'aa', 'इ': 'i', 'ई': 'ee', 'उ': 'u', 'ऊ': 'oo', 'ऋ': 'ri', 'ए': 'e', 'ऐ': 'ai', 'ओ': 'o', 'औ': 'au', 'ा': 'a', 'ि': 'i', 'ी': 'ee', 'ु': 'u', 'ू': 'oo',
  'ृ': 'ri', 'े': 'e', 'ै': 'ai', 'ो': 'o', 'ौ': 'au', 'ं': 'n', 'ँ': 'n', 'ः': 'h', 'ॅ': 'e', 'ॉ': 'o',
};
const _nukta = {'क़': 'q', 'ख़': 'kh', 'ग़': 'g', 'ज़': 'z', 'ड़': 'r', 'ढ़': 'rh', 'फ़': 'f'};

String toLatin(String text) {
  var s = text;
  _nukta.forEach((k, v) => s = s.replaceAll(k, v));
  s = s.replaceAll('़', '');
  final out = StringBuffer();
  for (final ch in s.runes.map(String.fromCharCode)) {
    if (_cons.containsKey(ch)) out.write(_cons[ch]);
    else if (_vow.containsKey(ch)) out.write(_vow[ch]);
    else if (ch == '्') continue; // halant
    else out.write(ch);
  }
  return out.toString();
}

/// Consonant skeleton: Ramesh / रमेश -> rms
String skeleton(String word) => toLatin(word)
    .toLowerCase()
    .replaceAll('ph', 'f').replaceAll('w', 'v').replaceAll('z', 'j').replaceAll('q', 'k').replaceAll('x', 'ks')
    .replaceAll(RegExp(r'c(?!h)'), 'k')
    .replaceAll(RegExp('[^a-z]'), '')
    .replaceAll(RegExp('[aeiouyh]'), '')
    .replaceAllMapped(RegExp(r'(.)\1+'), (m) => m[1]!);

int _editDistance(String a, String b) {
  final d = List.generate(a.length + 1, (i) => List<int>.filled(b.length + 1, 0));
  for (var i = 0; i <= a.length; i++) d[i][0] = i;
  for (var j = 0; j <= b.length; j++) d[0][j] = j;
  for (var i = 1; i <= a.length; i++) {
    for (var j = 1; j <= b.length; j++) {
      final c = a[i - 1] == b[j - 1] ? 0 : 1;
      d[i][j] = [d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + c].reduce((x, y) => x < y ? x : y);
    }
  }
  return d[a.length][b.length];
}

bool _soundsLike(String a, String b) => a == b || (a.length >= 3 && b.length >= 3 && _editDistance(a, b) <= 1);
bool hasDevanagari(String t) => RegExp('[ऀ-ॿ]').hasMatch(t);

/// A name or text value must come from the person's own words (stops the model inventing names).
/// It may be the same words in English letters: "RAMESH KUMAR" for "रमेश कुमार".
bool grounded(String value, List<String> heard) {
  final said = _norm(heard.join(' '));
  final words = _norm(value).split(' ').where((w) => w.length >= 2).toList();
  if (words.isEmpty) return true;
  if (words.any(said.contains)) return true;
  final saidSk = said.split(' ').map(skeleton).where((s) => s.isNotEmpty).toList();
  return words.any((w) { final k = skeleton(w); return k.isNotEmpty && saidSk.any((h) => _soundsLike(k, h)); });
}

class ValueCheck {
  final bool ok, needsConfirm;
  final String value, reason, errKey;
  const ValueCheck.ok(this.value, this.needsConfirm) : ok = true, reason = '', errKey = '';
  const ValueCheck.bad(this.reason, [this.errKey = '']) : ok = false, value = '', needsConfirm = false;
}

ValueCheck checkValue(Session s, FieldDef f, String raw, {bool typed = false}) {
  final value = s.masker.unmask(raw);
  if (RegExp(r'<(NUM|EMAIL)_\d+>').hasMatch(value)) {
    return const ValueCheck.bad("that token is not in the person's message; pass the number as digits (for example 5000), or ask them");
  }
  final r = validateAnswer(f, value);
  if (!r.ok) return ValueCheck.bad(_reasons[r.error] ?? 'not valid', r.error);
  if (RegExp('account', caseSensitive: false).hasMatch(f.id) && !RegExp(r'^\d{9,18}$').hasMatch(r.value)) {
    return const ValueCheck.bad('an account number has 9 to 18 digits', 'account');
  }
  final textLike = f.type == 'name' || f.type == 'text';
  if (!typed && textLike && !grounded(value, s.heard)) return const ValueCheck.bad('the person did not say this; use only their own words');
  final spelled = !typed && textLike && !hasDevanagari(value) && hasDevanagari(s.heard.join(' '));
  return ValueCheck.ok(r.value, (!typed && confirmTypes.contains(f.type)) || spelled);
}

void setAnswer(Session s, FieldDef f, String value, {bool typed = false, bool needsConfirm = false}) {
  s.answers[f.id] = value;
  s.skipped.remove(f.id);
  if (typed) { s.typed.add(f.id); s.confirmed.add(f.id); s.unconfirmed.remove(f.id); }
  else if (needsConfirm) { s.unconfirmed.add(f.id); s.confirmed.remove(f.id); }
  if (s.review == 'confirmed') s.review = 'not shown';
  _recomputeDerived(s, f.id);
}

// Yes / no inside a natural sentence
const _noWords = {'no', 'nope', 'not', 'wrong', 'incorrect', 'nahi', 'nahin', 'nai', 'galat', 'नहीं', 'नही', 'ना', 'गलत', 'ग़लत'};
const _yesWords = {'yes', 'yeah', 'yep', 'ok', 'okay', 'correct', 'right', 'sure', 'confirm', 'haan', 'han', 'ha', 'ji', 'sahi', 'theek', 'thik', 'bilkul',
  'हाँ', 'हां', 'हा', 'जी', 'सही', 'ठीक', 'बिल्कुल', 'बिलकुल', 'पक्का'};
String? yesNo(String text) {
  final cmd = parseCommand(text);
  if (cmd == 'yes' || cmd == 'no') return cmd;
  final words = _norm(text).split(' ');
  if (words.length > 8) return null;
  if (words.any(_noWords.contains)) return 'no';
  if (words.any(_yesWords.contains)) return 'yes';
  return null;
}

/// The person's message, before it goes to the agent: yes / no is handled here when the app waits
/// for a confirmation (so confirmations are enforced by code), and numbers are masked.
String prepareUserMessage(Session s, String text) {
  final raw = text.trim();
  s.heard.add(raw);
  if (s.heard.length > 6) s.heard.removeAt(0);
  final cmd = yesNo(raw);
  final notes = <String>[];
  final aw = s.awaiting;
  if (aw != null && aw.kind == 'confirm') {
    if (cmd == 'yes') {
      for (final id in aw.ids) { s.unconfirmed.remove(id); s.confirmed.add(id); }
      notes.add('app: the person confirmed ${aw.ids.join(', ')}');
    } else if (cmd == 'no') {
      for (final id in aw.ids) { s.answers.remove(id); s.unconfirmed.remove(id); _recomputeDerived(s, id); }
      notes.add('app: the person said ${aw.ids.join(', ')} is wrong and it was cleared; if this message gives the new value, fill it now, otherwise ask for it');
    }
    s.awaiting = null;
  } else if (aw != null && aw.kind == 'review') {
    if (cmd == 'yes' && s.unconfirmed.isEmpty && missing(s).isEmpty) {
      s.review = 'confirmed';
      notes.add('app: the person confirmed the review is correct; you may call finish');
    }
    s.awaiting = null;
  }
  final masked = s.masker.mask(raw);
  return notes.isEmpty ? masked : '$masked\n[${notes.join('; ')}]';
}

/// What tools do on screen (implemented by the talk screen)
abstract class AgentUi {
  Future<void> openForm(FormDef form);
  Future<void> requestPhoto();
  Future<void> refresh(String fieldId);
  Future<void> openKeypad(FieldDef f);
  Future<void> showConfirm(List<FieldDef> fields);
  Future<void> showGuide(FieldDef f);
  Future<void> setLang(String lang);
  Future<void> showReview();
  Future<void> finish();
}

class ToolResult {
  final Map<String, dynamic> response;
  final bool waiting;
  const ToolResult(this.response, [this.waiting = false]);
}

Future<ToolResult> execTool(Session s, String name, Map args, AgentUi ui) async {
  FieldDef? field(dynamic id) {
    if (s.form == null) return null;
    for (final f in s.form!.fields) { if (f.id == '$id') return f; }
    return null;
  }
  const noForm = ToolResult({'error': 'no form is open; call open_form or request_photo first'});
  List<String> stillEmpty() => missing(s).map((f) => f.id).toList();

  switch (name) {
    case 'open_form':
      FormDef? form;
      for (final f in s.library) { if (f.id == '${args['form_id']}') form = f; }
      if (form == null) return ToolResult({'error': 'no form with id ${args['form_id']}'});
      openFormIn(s, form);
      await ui.openForm(form);
      return ToolResult({'ok': true, 'opened': form.title.en, 'ask_for': stillEmpty()});
    case 'request_photo':
      s.awaiting = const Awaiting('photo');
      await ui.requestPhoto();
      return const ToolResult({'ok': true, 'note': 'camera opened; wait for the result'}, true);
    case 'set_fields':
      if (s.form == null) return noForm;
      final results = <Map<String, dynamic>>[];
      for (final item in (args['fields'] as List? ?? const [])) {
        final f = field((item as Map)['field_id']);
        if (f == null) { results.add({'field_id': item['field_id'], 'status': 'rejected', 'reason': 'no such field'}); continue; }
        if (isAuto(s.form!, f)) { results.add({'field_id': f.id, 'status': 'rejected', 'reason': 'filled automatically'}); continue; }
        final c = checkValue(s, f, '${item['value'] ?? ''}');
        if (!c.ok) { results.add({'field_id': f.id, 'status': 'rejected', 'reason': c.reason}); continue; }
        setAnswer(s, f, c.value, needsConfirm: c.needsConfirm);
        await ui.refresh(f.id);
        results.add({'field_id': f.id, 'status': 'filled', if (c.needsConfirm) 'needs_confirmation': true});
      }
      return ToolResult({'results': results, 'still_empty': stillEmpty()});
    case 'clear_field':
      final f = field(args['field_id']);
      if (f == null) return const ToolResult({'error': 'no such field'});
      s.answers.remove(f.id);
      s.unconfirmed.remove(f.id);
      s.skipped.add(f.id);
      _recomputeDerived(s, f.id);
      await ui.refresh(f.id);
      return ToolResult({'ok': true, 'still_empty': stillEmpty()});
    case 'request_typing':
      final f = field(args['field_id']);
      if (f == null) return s.form == null ? noForm : const ToolResult({'error': 'no such field'});
      s.awaiting = Awaiting('typing', [f.id]);
      await ui.openKeypad(f);
      return const ToolResult({'ok': true, 'note': 'keypad open; wait for the person to type'}, true);
    case 'confirm_values':
      if (s.form == null) return noForm;
      final ids = ((args['field_ids'] as List?) ?? const []).map((e) => '$e').where((id) => (s.answers[id] ?? '').isNotEmpty && field(id) != null).toList();
      if (ids.isEmpty) return const ToolResult({'error': 'none of these fields has a value to confirm'});
      s.awaiting = Awaiting('confirm', ids);
      await ui.showConfirm(ids.map((id) => field(id)!).toList());
      return const ToolResult({'ok': true, 'note': 'values shown and read aloud; wait for yes or no'}, true);
    case 'show_find_guide':
      final f = field(args['field_id']);
      if (f == null) return s.form == null ? noForm : const ToolResult({'error': 'no such field'});
      await ui.showGuide(f);
      return ToolResult({'ok': true, 'guide': f.help?.en ?? 'no guide for this field'});
    case 'set_language':
      s.lang = args['lang'] == 'hi' ? 'hi' : 'en';
      await ui.setLang(s.lang);
      return const ToolResult({'ok': true});
    case 'show_review':
      if (s.form == null) return noForm;
      final empty = stillEmpty();
      if (empty.isNotEmpty) return ToolResult({'refused': true, 'reason': 'these fields are still empty', 'fields': empty});
      if (s.unconfirmed.isNotEmpty) return ToolResult({'refused': true, 'reason': 'confirm these first with confirm_values', 'fields': s.unconfirmed.toList()});
      s.review = 'shown';
      s.awaiting = const Awaiting('review');
      await ui.showReview();
      return const ToolResult({'ok': true, 'note': 'review shown; ask if everything is correct and wait'}, true);
    case 'finish':
      if (s.form == null) return noForm;
      if (s.review != 'confirmed') return const ToolResult({'refused': true, 'reason': 'the person has not confirmed the review yet; call show_review'});
      s.awaiting = null;
      await ui.finish();
      return const ToolResult({'ok': true, 'note': 'final form shown with the steps to do by hand'});
    default:
      return ToolResult({'error': 'unknown tool $name'});
  }
}

/// The keypad's Done button: typed values go straight onto the form and never reach the model
ValueCheck typedValue(Session s, FieldDef f, String text) {
  final c = checkValue(s, f, text, typed: true);
  if (!c.ok) return c;
  setAnswer(s, f, c.value, typed: true);
  if (s.awaiting?.kind == 'typing') s.awaiting = null;
  return c;
}
