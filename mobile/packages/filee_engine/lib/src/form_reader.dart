/// Reading a new form from a photo: the instruction for a model that sees the photo, turning its JSON into a safe
/// [FormSkill] (a port of `cleanForm` in lib/gemini.js), and a score against a form we already know, so the ways of
/// reading can be compared on the phone (the user's rule: use AICore only if it measures better).
library;

import 'dart:convert';

import 'rules.dart';
import 'skill.dart';
import 'translit.dart';

const readerTypes = ['text', 'name', 'date', 'number', 'phone', 'aadhaar', 'pincode', 'email', 'ifsc', 'choice'];
const _maxFields = 40;

/// Kept short on purpose: the model writes its answer word by word, so every extra key is time the person waits.
/// The questions are written by code ([formFromReader]) and the boxes come from the page itself ([placeFields]).
const readerPrompt = '''You are reading a photo of a BLANK paper form. List every field a person must fill in, in reading order.
Skip office-use-only sections, instructions, signatures and photo boxes.
Return ONLY compact JSON, with no line breaks or indentation, in this shape:
{"title_en":"form title in English","title_hi":"form title in Hindi","fields":[{"label_en":"short field name","label_hi":"same in Hindi","type":"text"},{"label_en":"what is being chosen","label_hi":"same in Hindi","type":"choice","options":[{"en":"first tick box","hi":"same in Hindi"},{"en":"second tick box","hi":"same in Hindi"}]}]}
Rules:
- type is one of: text, name, date, number, phone, aadhaar, pincode, email, ifsc, choice.
- Use "name" for person names, "date" for dates, "phone" for mobile numbers, "aadhaar" for 12-digit Aadhaar, "pincode" for 6-digit PIN codes, "email" for email addresses, "ifsc" for bank IFSC codes, "number" for amounts or account numbers, "choice" only when the form lists options to tick, otherwise "text".
- A question with tick boxes is ONE choice field, named for the question, with every box as an option in the order printed.
- Add no other keys.''';

/// The JSON object in a model's reply (it may wrap it in ``` fences or add words around it).
Object? parseReaderJson(String text) {
  final cleaned = text.trim().replaceFirst(RegExp(r'^```(?:json)?\s*', caseSensitive: false), '').replaceFirst(RegExp(r'\s*```$'), '');
  try {
    return jsonDecode(cleaned);
  } on FormatException {
    final a = cleaned.indexOf('{'), b = cleaned.lastIndexOf('}');
    if (a >= 0 && b > a) {
      try {
        return jsonDecode(cleaned.substring(a, b + 1));
      } on FormatException {
        // cut off mid-way (the model ran out of room): keep the fields that are complete
        final cut = cleaned.substring(a);
        for (var end = cut.lastIndexOf('}'); end > 0; end = cut.lastIndexOf('}', end - 1)) {
          try {
            return jsonDecode('${cut.substring(0, end + 1)}]}');
          } on FormatException {
            continue;
          }
        }
      }
    }
    throw const FormatException('the reader did not return JSON');
  }
}

String _str(Object? v, [String fallback = '']) => v is String && v.trim().isNotEmpty ? v.trim() : fallback;
double _clamp01(double n) => n < 0 ? 0 : (n > 1 ? 1 : n);

FormBox? _box(Map item) {
  double x, y, w, h;
  final b2 = item['box_2d'];
  if (b2 is List && b2.length == 4 && b2.every((n) => n is num)) {
    final [ymin, xmin, ymax, xmax] = [for (final n in b2) (n as num).toDouble()];
    x = xmin / 1000;
    y = ymin / 1000;
    w = (xmax - xmin) / 1000;
    h = (ymax - ymin) / 1000;
  } else {
    return null;
  }
  if (![x, y, w, h].every((n) => n.isFinite) || w <= 0 || h <= 0) return null;
  x = _clamp01(x);
  y = _clamp01(y);
  w = w > 1 - x ? 1 - x : w;
  h = h > 1 - y ? 1 - y : h;
  if (w < 0.01 || h < 0.003) return null;
  double r(double n) => double.parse(n.toStringAsFixed(4));
  return FormBox(r(x), r(y), r(w), r(h));
}

/// The model sometimes calls an IFSC code or an Aadhaar number plain text; a clear label settles it, so the app's
/// checks for that type apply.
String _typeFromLabel(String label, String type) {
  if (type == 'choice') return type;
  final l = label.toLowerCase();
  if (RegExp(r'\bifsc\b').hasMatch(l)) return 'ifsc';
  if (RegExp(r'aadh?aa?r').hasMatch(l)) return 'aadhaar';
  if (RegExp(r'\bpin ?code\b|\bpostal code\b').hasMatch(l)) return 'pincode';
  if (RegExp(r'\be-?mail\b').hasMatch(l)) return 'email';
  if (RegExp(r'\bmobile\b|\bphone\b').hasMatch(l)) return 'phone';
  if (RegExp(r'date of birth|\bdob\b').hasMatch(l)) return 'date';
  if (RegExp(r'\bpan\b').hasMatch(l)) return 'pan';
  return type;
}

String _slug(String s) {
  final t = s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_').replaceAll(RegExp(r'^_+|_+$'), '');
  return t.length > 30 ? t.substring(0, 30) : t;
}

/// Things that belong to the person filling the form: asked as "your", everything else as "the".
final _personal = RegExp(
    r'name|birth|\bage\b|gender|\bsex\b|category|caste|religion|marital|nationality|occupation|income|address|'
    r'\bflat\b|road|street|area|locality|town|district|state|pin ?code|mobile|phone|e-?mail|aadh?aar|\bpan\b|account',
    caseSensitive: false);

/// The question read aloud for a field the model named: "Applicant's Name (in clear letters)" is asked as
/// "What is your name?".
Bilingual _ask(Bilingual label) {
  var en = label.en
      .replaceAll(RegExp(r'\(.*?\)'), ' ')
      .replaceFirst(RegExp(r"^\s*(the )?applicant'?s?\s+", caseSensitive: false), '')
      .replaceAll(RegExp(r'\bNo\b\.?', caseSensitive: false), 'number')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (en.isEmpty) en = label.en;
  // small letters, except short capitals (PAN, IFSC) and proper names
  final words = en.split(' ').map((w) => (w.length > 1 && w == w.toUpperCase()) || w == 'Aadhaar' ? w : w.toLowerCase()).join(' ');
  return Bilingual('What is ${_personal.hasMatch(en) ? 'your' : 'the'} $words?', '${label.hi.replaceAll(RegExp(r'\(.*?\)'), '').trim()} क्या है?');
}

/// Where a field sits until [placeFields] finds its place (a field it cannot place is listed, never drawn).
const _noBox = FormBox(0, 0, 0.01, 0.01);

/// Tick boxes listed one by one ("Mode of transaction Cash", "Mode of transaction Cheque", both "choice" with no
/// options) as the one question they are, its options being the words that differ.
List<Object?> _joinTicks(List<Object?> list) {
  List<String> words(Object? item, String key) => item is Map ? _str(item[key]).split(RegExp(r'\s+')) : const [];
  bool loose(Object? i) => i is Map && i['type'] == 'choice' && !(i['options'] is List && (i['options'] as List).length >= 2);
  int same(List<String> a, List<String> b) {
    var n = 0;
    while (n < a.length && n < b.length && a[n].toLowerCase() == b[n].toLowerCase()) {
      n++;
    }
    return n;
  }

  final out = <Object?>[];
  for (var i = 0; i < list.length;) {
    var end = i + 1, shared = 0;
    final first = words(list[i], 'label_en');
    while (loose(list[i]) && end < list.length && loose(list[end])) {
      final n = same(first, words(list[end], 'label_en'));
      if (n < 2 || (shared != 0 && n < shared)) break;
      shared = n;
      end++;
    }
    if (end == i + 1) {
      out.add(list[i++]);
      continue;
    }
    final group = list.sublist(i, end);
    var sharedHi = words(group.first, 'label_hi').length;
    for (final g in group.skip(1)) {
      final n = same(words(group.first, 'label_hi'), words(g, 'label_hi'));
      if (n < sharedHi) sharedHi = n;
    }
    out.add({
      'label_en': first.take(shared).join(' '),
      'label_hi': words(group.first, 'label_hi').take(sharedHi).join(' '),
      'type': 'choice',
      'options': [
        for (final g in group) {'en': words(g, 'label_en').skip(shared).join(' '), 'hi': words(g, 'label_hi').skip(sharedHi).join(' ')}
      ],
    });
    i = end;
  }
  return out;
}

/// "3. Marital status:" as "Marital status".
String _unnumbered(String label) {
  final s = label.replaceFirst(RegExp(r'^\s*\d{1,2}\s*[.)]\s*'), '').replaceFirst(RegExp(r'[\s:：ः\-–]+$'), '');
  return s.isEmpty ? label : s;
}

/// The reader's JSON as a form skill: unknown types become text, ids are
/// made from the English labels. Throws [FormatException] when nothing usable is left.
FormSkill formFromReader(Object? raw, {required String image}) {
  // Nano sometimes wraps the whole answer in a list: [{"title_en": ..., "fields": [...]}]
  if (raw is List && raw.length == 1 && raw.first is Map && (raw.first as Map)['fields'] is List) raw = raw.first;
  final list = raw is List ? raw : (raw is Map ? raw['fields'] : null);
  if (list is! List || list.isEmpty) throw const FormatException('no fields were found in the photo');
  final used = <String>{};
  final fields = <SkillField>[];
  for (final item in _joinTicks(list).take(_maxFields)) {
    if (item is! Map) continue;
    final en = _unnumbered(_str(item['label_en']));
    if (en.isEmpty) continue;
    final hi = _unnumbered(_str(item['label_hi'], en));
    final box = _box(item) ?? _noBox;
    final said = '${item['type']}'.toLowerCase();
    var type = _typeFromLabel(en, readerTypes.contains(said) ? said : 'text');
    var id = _slug(en);
    if (id.isEmpty) id = 'field_${fields.length + 1}';
    while (!used.add(id)) {
      id = '${id}_2';
    }
    var options = <ChoiceOption>[];
    if (type == 'choice') {
      options = [
        for (final o in (item['options'] is List ? item['options'] as List : const []))
          if (o is String && o.trim().isNotEmpty)
            ChoiceOption(o.trim(), o.trim(), [o.trim().toLowerCase()])
          else if (o is Map && _str(o['en']).isNotEmpty)
            ChoiceOption(_str(o['en']), _str(o['hi'], _str(o['en'])), [_str(o['en']).toLowerCase(), _str(o['hi'])]),
      ].take(12).toList();
      if (options.length < 2) {
        type = 'text';
        options = [];
      }
    }
    fields.add(SkillField(
      id: id,
      type: type,
      label: Bilingual(en, hi),
      question: _ask(Bilingual(en, hi)),
      box: box,
      options: options,
    ));
  }
  if (fields.isEmpty) throw const FormatException('no usable fields were found in the photo');
  final titleEn = raw is Map ? _str(raw['title_en'], 'Uploaded form') : 'Uploaded form';
  return FormSkill(
    id: 'uploaded',
    title: Bilingual(titleEn, raw is Map ? _str(raw['title_hi'], titleEn) : titleEn),
    image: image,
    fields: fields,
  );
}

/// How well a reading matches a form we know.
class FormReadScore {
  final int total; // fields of the known form
  final int found; // matched by label
  final int placed; // matched and the box is where the answer goes
  final int typed; // matched with the right type
  final int extra; // fields the reader made up or split
  final List<String> missed;
  const FormReadScore(this.total, this.found, this.placed, this.typed, this.extra, this.missed);

  Map<String, Object?> toJson() => {'total': total, 'found': found, 'placed': placed, 'typed': typed, 'extra': extra, 'missed': missed};
  @override
  String toString() => 'found $found/$total, placed $placed, typed $typed, extra $extra';
}

Set<String> _tokens(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
    .split(' ')
    .where((w) => w.length > 1 && !const {'of', 'the', 'no', 'rs', 'your', 'in', 'and', 'to'}.contains(w))
    .toSet();

double _labelMatch(String a, String b) {
  final x = _tokens(a), y = _tokens(b);
  if (x.isEmpty || y.isEmpty) {
    // labels made only of small words ("TO:", "No."): the same letters count
    String bare(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    return bare(a).isNotEmpty && bare(a) == bare(b) ? 1 : 0;
  }
  return x.intersection(y).length / (x.length < y.length ? x.length : y.length);
}

/// Each known field is matched to the read field with the most similar English label (half the words shared, or
/// the read box's centre inside the known box when the labels differ). "Placed": the read box's centre lies inside
/// the known answer box, grown by 2% of the page.
FormReadScore scoreFormRead(FormSkill truth, FormSkill got) {
  final want = truth.fields; // all of them: a reader cannot know which ones the app works out itself
  final free = [...got.fields];
  var found = 0, placed = 0, typed = 0;
  final missed = <String>[];
  bool inside(FormBox t, FormBox g) {
    final cx = g.x + g.w / 2, cy = g.y + g.h / 2;
    return cx >= t.x - 0.02 && cx <= t.x + t.w + 0.02 && cy >= t.y - 0.02 && cy <= t.y + t.h + 0.02;
  }

  for (final t in want) {
    SkillField? best;
    var bestScore = 0.0;
    for (final g in free) {
      var s = _labelMatch(t.label.en, g.label.en);
      if (s < 0.5 && inside(t.box, g.box)) s = 0.5;
      if (s > bestScore) {
        best = g;
        bestScore = s;
      }
    }
    if (best == null || bestScore < 0.5) {
      missed.add(t.id);
      continue;
    }
    free.remove(best);
    found++;
    if (inside(t.box, best.box)) placed++;
    if (t.type == best.type) typed++;
  }
  return FormReadScore(want.length, found, placed, typed, free.length, missed);
}

// ---------------------------------------------------------------------------------------------------------------
// Placing the answer boxes from on-device text recognition (where each printed line is). A model that sees the
// photo knows what the fields are but guesses their boxes; the text recognizer knows exactly where the labels are.

/// One printed line found on the photo, in page fractions.
class OcrLine {
  final String text;
  final FormBox box;
  final List<OcrLine> words; // the line word by word, when the recognizer gave them
  const OcrLine(this.text, this.box, [this.words = const []]);
  double get left => box.x;
  double get right => box.x + box.w;
  double get top => box.y;
  double get bottom => box.y + box.h;
}

class OcrPage {
  final int width, height;
  final List<OcrLine> lines;
  const OcrPage(this.width, this.height, this.lines);

  /// From the "filee/ocr" channel: {width, height, lines: [{text, box: [l, t, r, b] in pixels}]}.
  factory OcrPage.fromJson(Map m) {
    final w = (m['width'] as num).toInt(), h = (m['height'] as num).toInt();
    List<OcrLine> read(Object? list) => [
          for (final l in (list is List ? list : const []))
            if (l is Map && l['box'] is List && (l['box'] as List).length == 4)
              OcrLine('${l['text']}', () {
                final [a, b, c, d] = [for (final n in l['box'] as List) (n as num).toDouble()];
                return FormBox(a / w, b / h, (c - a) / w, (d - b) / h);
              }(), read(l['words'])),
        ];
    return OcrPage(w, h, read(m['lines']));
  }
}

final _devanagariChar = RegExp(r'[ऀ-ॿ]');

/// A blank to be written over: dots, a dashed line, or a printed date slot. Text recognition often reads the slot's
/// dividers as I, l or 1 ("DD| MMIYYYY"), so those count as dividers.
bool _isPlaceholder(String text) {
  final t = text.trim();
  if (RegExp(r'^[\s.:_|\-–/]*$').hasMatch(t)) return true;
  return _isDateSlot(t);
}

bool _isDateSlot(String text) =>
    RegExp(r'^(dd|d d)?(mm|m m)(yyyy|y y y y|yy)$').hasMatch(text.toLowerCase().replaceAll(RegExp(r'[\s|/\\.\-:_\[\]il1!]'), ''));

/// A piece of a printed date slot read on its own ("DO" for DD, "MM/YYYY"): never a field of its own.
bool _isDatePiece(String text) => RegExp(r'^(d[do0o]|mm|yy|yyyy|mm[|/\\\s.\-]*yyyy|d[d0o][|/\\\s.\-]*mm([|/\\\s.\-]*yyyy)?)[|/il1!\s]*$', caseSensitive: false)
    .hasMatch(text.trim());

/// A printed DD MM YYYY slot inside a line, however garbled ("bD}MM}yyyy", "DD |MMỊYYYY", run into the next cell's
/// words): the "MM … YY" part is what text recognition keeps.
final _slotInLine = RegExp(r'(?:[db][d0o]?[\s|/\\.\-}{\]\[il1ị!]{0,3})?mm[\s|/\\.\-}{\]\[il1ị!]{0,3}y{2,4}', caseSensitive: false);

/// Where the date slot is on this line, as a box, or null.
FormBox? _dateSlotOn(OcrLine l) {
  final m = _slotInLine.firstMatch(l.text);
  if (m == null) return null;
  final per = l.box.w / l.text.length;
  var from = l.left + per * m.start;
  final to = l.left + per * m.end;
  if (!m[0]!.toLowerCase().startsWith(RegExp('[db]'))) from -= per * 3; // the DD was lost
  return FormBox(from, l.top, to - from, l.box.h);
}

/// "Total Rupees" (also misread "Totl"): a sum, not the place to write it in words.
final _totalLine = RegExp(r'\bto?ta?[a-z]{0,2}l\b|\btota[a-z]?\b', caseSensitive: false);

/// The printed line an amount in words is written on.
bool _isWordsLine(String text) => _inWords.hasMatch(text) && !_totalLine.hasMatch(text);

/// Labels that name a row of boxes.
final _boxKinds = <(RegExp, String, String, String, String)>[
  (RegExp(r'\bdate\b|[a-z]?ate\s*/\s*दिना', caseSensitive: false), 'date', 'date', 'Date', 'तारीख'),
  (RegExp(r'\bmobile\b|\bphone\b', caseSensitive: false), 'mobile_number', 'phone', 'Mobile number', 'मोबाइल नंबर'),
  (RegExp(r'\bpan?\s*no\b|\bpan\b', caseSensitive: false), 'pan_number', 'pan', 'PAN number', 'पैन नंबर'),
  (RegExp(r'\ba[^\s]{0,3}o?unt\s*(no|number)\b', caseSensitive: false), 'account_number', 'number', 'Account number', 'खाता क्रमांक'),
];

bool _overlap(FormBox a, FormBox b) {
  final w = (a.x + a.w < b.x + b.w ? a.x + a.w : b.x + b.w) - (a.x > b.x ? a.x : b.x);
  final h = (a.y + a.h < b.y + b.h ? a.y + a.h : b.y + b.h) - (a.y > b.y ? a.y : b.y);
  return w > 0.01 && h > 0.005;
}

/// How much of [a] lies inside [b], 0 to 1.
double _covered(FormBox a, FormBox b) {
  final w = (a.x + a.w < b.x + b.w ? a.x + a.w : b.x + b.w) - (a.x > b.x ? a.x : b.x);
  final h = (a.y + a.h < b.y + b.h ? a.y + a.h : b.y + b.h) - (a.y > b.y ? a.y : b.y);
  return w > 0 && h > 0 ? w * h / (a.w * a.h) : 0;
}

/// Cash-counting words: not questions when the form has a table of notes (they are filled at the counter).
final _cashTable = RegExp(r'\b(count|coins?|total|denom(ination)?)\b', caseSensitive: false);

bool _mostlyHindi(String s) {
  final letters = s.replaceAll(RegExp(r'[\s\p{P}\d]', unicode: true), '');
  return letters.isNotEmpty && _devanagariChar.allMatches(letters).length >= letters.length * 0.6;
}

/// Hindi labels alike, spaces aside ("खाता धारक" is printed "खाताधारक"): shared letter pairs (Dice).
double _hindiMatch(String label, String line) {
  List<String> pairs(String s) {
    final t = s.replaceAll(RegExp(r'[^ऀ-ॿ]|़'), '');
    return [for (var i = 0; i + 1 < t.length; i++) t.substring(i, i + 2)];
  }

  final a = pairs(label), b = pairs(line);
  if (a.length < 3 || b.isEmpty) return 0;
  final rest = [...b];
  var same = 0;
  for (final p in a) {
    if (rest.remove(p)) same++;
  }
  return 2 * same / (a.length + b.length);
}

/// Label likeness for placing: shared words over all words of both (Dice), so "Name of the Applicant" prefers the
/// line "Name of the Applicant" to a bare "Name:" elsewhere on the page.
double _dice(String a, String b) {
  final x = _tokens(a), y = _tokens(b);
  if (x.isEmpty || y.isEmpty) return _labelMatch(a, b);
  return 2 * x.intersection(y).length / (x.length + y.length);
}

/// About how many characters an answer of this type takes, to size a box when the space runs to the page edge.
int _expectedChars(String type) => switch (type) {
      'pincode' => 6,
      'date' => 10,
      'ifsc' => 11,
      'phone' => 12,
      'aadhaar' => 14,
      'number' => 14,
      'email' => 26,
      'name' => 28,
      _ => 40,
    };

final _signature = RegExp(r'\bsignature|\bsignatory|\bsign here\b|thumb impression', caseSensitive: false);
final _officeUse = RegExp(r'\b(bank|office|official)\s+use\b|\bfor use by\b|\bcashier\b|\bauthori[sz]er\b', caseSensitive: false);
final _amountField = RegExp(r'\bamount\b|\brupees\b', caseSensitive: false);
final _saidInWords = RegExp(r'\bin words\b|\bin rupees\b', caseSensitive: false); // a field's label
final _inWords = RegExp(r'\brupees\b|\bin words\b|रुपये|शब्दों', caseSensitive: false);
final _rupeeSign = RegExp(r'^\s*(rs|र[ुू])\b\.?|₹', caseSensitive: false);

final _listedAgain = RegExp(r'\b(second|2nd) field\b|\((second|2nd|again|repeat)[^)]*\)', caseSensitive: false);

/// A label without "(second field)" and the like, to notice the same field listed again.
String _fieldKey(String label) {
  final bare = label.toLowerCase().replaceAll(RegExp(r'\(.*?\)|\b(second|2nd|again)\b|\bfield\b'), ' ');
  final words = _tokens(bare).toList()..sort();
  return words.isEmpty ? bare.trim() : words.join(' ');
}

String _bare(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

/// Pieces of one faint line, side by side at the same height, as one line.
List<Rule> _joinPieces(List<Rule> rules) {
  final out = <Rule>[];
  for (final r in [...rules]..sort((a, b) => a.from.compareTo(b.from))) {
    final i = out.indexWhere((o) => (o.at - r.at).abs() < 0.006 && r.from - o.to < 0.02 && r.from >= o.from);
    if (i < 0) {
      out.add(r);
    } else if (r.to > out[i].to) {
      out[i] = Rule(out[i].at, out[i].from, r.to);
    }
  }
  return out;
}

/// Letters and digits only, of the Latin part of a line: a stray letter from another script read into an English
/// word ("Ac৫ount") is dropped.
int _distance(String a, String b) {
  var prev = [for (var j = 0; j <= b.length; j++) j];
  for (var i = 1; i <= a.length; i++) {
    final cur = [i, ...List.filled(b.length, 0)];
    for (var j = 1; j <= b.length; j++) {
      final same = prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1);
      final other = (prev[j] < cur[j - 1] ? prev[j] : cur[j - 1]) + 1;
      cur[j] = same < other ? same : other;
    }
    prev = cur;
  }
  return prev[b.length];
}

/// The label printed with a letter or two misread ("Acount No", "PA No" for "PAN No"): the line, or its start, is
/// within one letter in seven of the label.
bool _misread(String label, String line) {
  final a = _bare(label), b = _bare(line);
  if (a.length < 5 || b.length < a.length - 2) return false;
  final slack = a.length ~/ 7 < 1 ? 1 : a.length ~/ 7;
  if (_distance(a, b) <= slack) return true;
  return b.length > a.length && _distance(a, b.substring(0, a.length)) <= slack;
}

double _r4(double n) => double.parse(n.toStringAsFixed(4));

FormBox _inPage(double x, double y, double w, double h) {
  x = _clamp01(x);
  y = _clamp01(y);
  if (x + w > 1) w = 1 - x;
  if (y + h > 1) h = 1 - y;
  return FormBox(_r4(x), _r4(y), _r4(w), _r4(h));
}

/// Where the ruled lines say the answer goes.
class _Slot {
  final FormBox box;
  final int? cells;
  const _Slot(this.box, {this.cells});
}

class _Page {
  final List<OcrLine> lines;
  final PageRules rules;
  final double lineH; // a typical printed line, in page fractions of the height
  final double aspect; // height / width
  _Page(this.lines, this.rules, this.lineH, this.aspect);

  /// Vertical rules that pass through height [y].
  List<double> verticalsAt(double y) {
    final xs = [for (final v in rules.vertical) if (v.from <= y && v.to >= y) v.at]..sort();
    // a double border counts once
    return [for (var i = 0; i < xs.length; i++) if (i == 0 || xs[i] - xs[i - 1] > 0.006) xs[i]];
  }

  /// A horizontal rule that a vertical one crosses, or that is closed at both ends by vertical ones, is a table
  /// border, not a line to write on.
  bool isBorder(Rule h) {
    bool meets(Rule v) => v.from <= h.at + 0.006 && v.to >= h.at - 0.006;
    bool closed(double x) => rules.vertical.any((v) => (v.at - x).abs() < 0.005 && meets(v));
    return rules.vertical.any((v) => v.at > h.from + 0.015 && v.at < h.to - 0.015 && meets(v)) || (closed(h.from) && closed(h.to));
  }

  bool _printOn(double x1, double x2, double top, double bottom, [Set<OcrLine> not = const {}]) => lines.any((l) {
        if (not.contains(l) || _isPlaceholder(l.text)) return false;
        final wide = (l.right < x2 ? l.right : x2) - (l.left > x1 ? l.left : x1);
        final midY = l.top + l.box.h / 2;
        return wide > 0.01 && midY > top && midY < bottom;
      });

  /// The line starts right after some other label, level with it: it is that label's blank.
  bool _anothers(Rule r, Set<OcrLine> own) => lines.any((l) =>
      !own.contains(l) && !_isPlaceholder(l.text) && r.from - l.right > -0.015 && r.from - l.right < 0.05 && (l.bottom - r.at).abs() < l.box.h * 0.6);

  /// The tick boxes on the label's row (or the question's row when the label is just a heading), left to right.
  List<FormBox> ticksBeside(OcrLine label) {
    final mid = label.top + label.box.h / 2;
    return [
      for (final t in rules.ticks)
        if (t.x > label.left && (t.y + t.h / 2 - mid).abs() < (t.h > label.box.h ? t.h : label.box.h) * 0.7) t
    ]..sort((a, b) => a.x.compareTo(b.x));
  }

  /// A blank line for this label: on its row or just under it, to the right of its start, else to its left.
  /// With [before] false only a line to the right counts.
  _Slot? underline(OcrLine label, double bottom, Set<OcrLine> own, {bool before = true}) {
    final h = label.box.h;
    final near = [
      for (final r in _joinPieces(rules.horizontal))
        if (r.at > label.top + h * 0.5 && r.at < bottom + h * 2.2 && !isBorder(r) && r.length > 0.07 && !_anothers(r, own)) r
    ]..sort((a, b) => (a.at - bottom).abs().compareTo((b.at - bottom).abs()));
    for (final right in [true, if (before) false]) {
      for (final r in near) {
        if (right ? !(r.to > label.right + 0.04 && r.from > label.left - 0.01) : !(r.to <= label.left + 0.01 && r.to > label.left - 0.12)) continue;
        final x = right && r.from < label.right + 0.01 ? label.right + 0.01 : r.from;
        final tall = h * 1.7 > lineH * 1.5 ? h * 1.7 : lineH * 1.5;
        if (_printOn(x, r.to, r.at - tall * 0.8, r.at, own)) continue; // there is print above it already
        return _Slot(_inPage(x, r.at - tall, r.to - x, tall));
      }
    }
    return null;
  }

  /// Rows of small equal boxes (one letter each): where they are and how many.
  late final List<({FormBox box, int count})> boxRows = () {
    final out = <({FormBox box, int count})>[];
    final rest = [...rules.vertical]..sort((a, b) => a.at.compareTo(b.at));
    while (rest.isNotEmpty) {
      final first = rest.removeAt(0);
      // the upright lines that start and end where this one does, going right in equal steps
      final run = [first];
      for (final v in [...rest]) {
        if ((v.from - first.from).abs() > 0.015 || (v.to - first.to).abs() > 0.015) continue;
        final step = v.at - run.last.at;
        if (step < 0.004) {
          rest.remove(v);
          continue;
        }
        if (step > 0.045) break;
        if (run.length > 1 && (step - (run[1].at - run[0].at)).abs() > (run[1].at - run[0].at) * 0.35) break;
        run.add(v);
        rest.remove(v);
      }
      if (run.length < 4) continue;
      // the first and last box often share a side with a table border, which is longer than the others
      final step = run[1].at - run[0].at;
      bool closes(double x) => rules.vertical.any((v) => (v.at - x).abs() < step * 0.35 && v.from <= first.from + 0.015 && v.to >= first.to - 0.015);
      var lo = run.first.at, hi = run.last.at, lines = run.length;
      for (final (at, before) in [(lo - step, true), (hi + step, false)]) {
        if (!closes(at)) continue;
        final v = rules.vertical.firstWhere((v) => (v.at - at).abs() < step * 0.35 && v.from <= first.from + 0.015 && v.to >= first.to - 0.015);
        if (before) lo = v.at;
        if (!before) hi = v.at;
        lines++;
        rest.remove(v);
      }
      if (lines < 6) continue;
      out.add((box: _inPage(lo, first.from, hi - lo, first.to - first.from), count: lines - 1));
    }
    return out;
  }();

  /// The row of boxes this label names: it starts right after the label, level with it or with its second line.
  _Slot? cells(OcrLine label, double bottom) {
    final h = label.box.h;
    final near = [
      for (final r in boxRows)
        if (r.box.x > label.right - 0.004 &&
            r.box.x - label.right < 0.2 &&
            r.box.y < bottom + h &&
            r.box.y + r.box.h > label.top &&
            // nothing upright between the two: a cell border there means the boxes belong to someone else
            !verticalsAt(label.top + h / 2).any((x) => x > label.right + 0.004 && x < r.box.x - 0.004))
          r
    ]..sort((a, b) => a.box.x.compareTo(b.box.x));
    return near.isEmpty ? null : _Slot(near.first.box, cells: near.first.count);
  }

  /// The label heads a table column (two empty rows lie under it): the answer goes in the first of them.
  _Slot? column(OcrLine label) {
    final mid = label.top + label.box.h / 2;
    final xs = verticalsAt(mid);
    final left = xs.where((x) => x < label.left + 0.005).lastOrNull, right = xs.where((x) => x > label.right - 0.005).firstOrNull;
    if (left == null || right == null) return null;
    final centre = (left + right) / 2;
    final below = [
      for (final r in rules.horizontal)
        if (r.at > label.bottom && r.from <= centre && r.to >= centre) r.at
    ];
    if (below.length < 3) return null;
    final row = below[1] - below[0], next = below[2] - below[1];
    if (row > lineH * 5 || (next - row).abs() > row * 0.35) return null;
    if (_printOn(left, right, below[0], below[2])) return null;
    return _Slot(_inPage(left + 0.006, below[0] + row * 0.1, right - left - 0.012, row * 0.85));
  }

  /// The borders above and below a point.
  (double?, double?) between(double x, double y) {
    double? top, bottom;
    for (final h in rules.horizontal) {
      if (h.from > x || h.to < x) continue;
      if (h.at < y) top = h.at;
      if (h.at > y && bottom == null) bottom = h.at;
    }
    return (top, bottom);
  }

  /// The empty table cell to the right of the label's cell.
  _Slot? cellRight(OcrLine label, double mid) {
    final xs = verticalsAt(mid).where((x) => x > label.right - 0.004).toList();
    if (xs.length < 2 || xs.first - label.right > 0.25) return null;
    final a = xs[0], b = xs[1];
    if (b - a < 0.06) return null;
    final (top, bottom) = between((a + b) / 2, mid);
    if (top == null || bottom == null || bottom - top > lineH * 8) return null;
    if (_printOn(a, b, top, bottom)) return null;
    final pad = 0.006;
    return _Slot(_inPage(a + pad, top + (bottom - top) * 0.15, b - a - pad * 2, (bottom - top) * 0.7));
  }
}

/// English names of the options Hindi forms commonly print, by the letters alone.
const _commonOptions = {
  'पुरुष': 'Male', 'महिला': 'Female', 'अन्य': 'Other', 'विवाहित': 'Married', 'अविवाहित': 'Unmarried',
  'तलाकशुदाविधवा': 'Divorced or Widowed', 'विधवा': 'Widowed', 'तलाकशुदा': 'Divorced', 'हाँ': 'Yes', 'हां': 'Yes', 'नहीं': 'No',
  'अना': 'General', 'सामान्य': 'General', 'अजा': 'SC', 'अजजा': 'ST', 'अपिव': 'OBC', 'आपिव': 'EWS',
};

ChoiceOption _printedOption(String printed) {
  final hi = printed.replaceFirst(RegExp(r'[\s.,:;|_\-।]+$'), '').trim();
  final letters = hi.replaceAll(RegExp(r'[^ऀ-ॿ]|़'), '');
  var shown = hi;
  var en = _commonOptions[letters];
  if (en == null && letters.length >= 5) {
    // one letter misread ("अवियाहित"): the common word it can only be
    final near = _commonOptions.keys.where((k) => _distance(k, letters) <= 1).toList();
    if (near.length == 1) {
      shown = near.single;
      en = _commonOptions[shown];
    }
  }
  en ??= hasDevanagari(hi) ? toLatin(hi) : hi;
  return ChoiceOption(en, shown, [en.toLowerCase(), shown]);
}

/// "Gender: Male" as "Gender": a tick question is named for the question, not for its first box.
String _questionName(String label) => label.split(RegExp(r'\s*[:：ः](\s+|$)')).first.trim();

/// The tick boxes of one question with what is printed by each. The words stand just before their boxes, just after
/// them, or under them. [question] is the field's name, to tell "Gender [] Male" from "Male [] Female []". Where one
/// more option is printed after the last box, its box was not seen (cut off by the edge): it is put where it belongs.
(List<ChoiceOption>, List<FormBox>)? _optionsByTicks(List<FormBox> ticks, List<OcrLine> lines, String question) {
  final words = [for (final l in lines) ...(l.words.isEmpty ? [l] : l.words)]..sort((a, b) => a.left.compareTo(b.left));
  String join(Iterable<OcrLine> w) => w.map((x) => x.text).join(' ').trim();
  bool letters(String s) => RegExp(r'[A-Za-zऀ-ॿ]').hasMatch(s);
  bool ends(OcrLine w) => RegExp(r'[:ः?]$').hasMatch(w.text) || RegExp(r'^\d+[.)]?$').hasMatch(w.text);
  List<OcrLine> onRow(FormBox t, double from, double to) => [
        for (final w in words)
          if ((w.top + w.box.h / 2 - (t.y + t.h / 2)).abs() < t.h * 0.7 && w.left >= from && w.left + w.box.w / 2 < to) w
      ];

  /// The words next to a box: what follows the question ("2. Gender:") and is at most three words.
  List<OcrLine> option(List<OcrLine> run) {
    run = run.sublist(run.lastIndexWhere(ends) + 1);
    return run.length > 3 ? run.sublist(run.length - 3) : run;
  }

  final before = <List<OcrLine>>[];
  for (var i = 0; i < ticks.length; i++) {
    final t = ticks[i];
    final run = option(onRow(t, i == 0 ? 0.0 : ticks[i - 1].x + ticks[i - 1].w * 0.8, t.x));
    if (!letters(join(run))) break;
    before.add(run);
  }
  final namesQuestion = before.isNotEmpty && _bare(question).isNotEmpty && _bare(join(before.first)) == _bare(question);
  if (before.length == ticks.length && !namesQuestion) {
    final options = [for (final run in before) _printedOption(join(run))];
    final boxes = [...ticks];
    final last = ticks.last;
    final trail = onRow(last, last.x + last.w * 0.8, 1.01).where((w) => letters(w.text) && w.text.length > 2).take(3).toList();
    final gap = ticks.first.x - before.first.last.right;
    if (trail.isNotEmpty && !trail.any(ends) && gap >= 0 && gap < 0.08 && trail.first.left - (last.x + last.w) < 0.2) {
      final box = _inPage(trail.last.right + gap, last.y, last.w, last.h);
      if (box.w > 0.02) {
        options.add(_printedOption(join(trail)));
        boxes.add(box);
      }
    }
    return (options, boxes);
  }

  final after = <String>[];
  for (var i = 0; i < ticks.length; i++) {
    final t = ticks[i];
    final s = join(option(onRow(t, t.x + t.w * 0.8, i + 1 < ticks.length ? ticks[i + 1].x : 1.01).take(3).toList()));
    if (!letters(s)) break;
    after.add(s);
  }
  if (after.length == ticks.length) return (after.map(_printedOption).toList(), ticks);

  final under = <String>[];
  for (final t in ticks) {
    final s = join(words.where((w) =>
        w.top > t.y + t.h * 0.6 && w.top - (t.y + t.h) < t.h * 1.5 && (w.left + w.box.w / 2 - (t.x + t.w / 2)).abs() < t.w * 0.9));
    if (!letters(s)) return null;
    under.add(s);
  }
  return (under.map(_printedOption).toList(), ticks);
}

/// Labels the model sometimes leaves off its list, though the form has a place for them.
final _oftenLeftOut = <(RegExp, String, String, String, String)>[
  (RegExp(r'\bmobile\b|मो\s*[.,]\s*न|मोबाइल', caseSensitive: false), 'mobile_number', 'phone', 'Mobile number', 'मोबाइल नंबर'),
  (RegExp(r'\be-?mail\b|ई\s*-?\s*मेल', caseSensitive: false), 'email', 'email', 'Email', 'ईमेल'),
  (RegExp(r'\bage\b|आय[ुू]|उम्र', caseSensitive: false), 'age', 'number', 'Age', 'आयु'),
];

/// The reading made into a form that can be filled: each field's box worked out from where its label is printed
/// and, when [rules] are given, from the form's ruled lines. Signatures become "by hand" steps, office-use and
/// repeated fields are dropped, and fields the app can work out (today's date, an amount in words) are not asked.
/// Also returns the ids of fields whose place was not found (listed, not drawn).
(FormSkill, Set<String>) placeFields(FormSkill read, OcrPage page, [PageRules rules = const PageRules()]) {
  final lines = page.lines.where((l) => l.text.trim().isNotEmpty).toList();
  final aspect = page.height / page.width; // a line height in page-y fractions times this is the same length in x
  final textLeft = lines.isEmpty ? 0.05 : lines.map((l) => l.left).reduce((a, b) => a < b ? a : b);
  final textRight = lines.isEmpty ? 0.95 : lines.map((l) => l.right).reduce((a, b) => a > b ? a : b);
  final heights = [for (final l in lines) l.box.h]..sort();
  final sheet = _Page(lines, rules, heights.isEmpty ? 0.012 : heights[heights.length ~/ 2], aspect);
  final used = <OcrLine>{};
  final unplaced = <String>{};
  final out = <SkillField>[];
  final noLabel = <String>{}; // ids with no printed label at all
  final seen = <String>{};

  bool sameRow(OcrLine l, double top, double bottom) {
    final overlap = (l.bottom < bottom ? l.bottom : bottom) - (l.top > top ? l.top : top);
    final smaller = (l.box.h < bottom - top ? l.box.h : bottom - top);
    return overlap > smaller * 0.4;
  }

  // A table of notes to count, headed "Denom": its column headings are not labels of anything to fill.
  final notes = lines.where((l) => RegExp(r'^\W*denom|^\s*म[ूु]ल्यवर्ग', caseSensitive: false).hasMatch(l.text)).firstOrNull;
  if (notes != null) {
    lines.removeWhere((l) => l != notes && l.left >= notes.left - 0.01 && l.top >= notes.top - l.box.h);
  }
  var amountPlaced = false;
  var signature = read.handSteps.isNotEmpty;
  for (var f in read.fields) {
    if (_signature.hasMatch(f.label.en)) {
      signature = true;
      continue;
    }
    if (_officeUse.hasMatch(f.label.en)) continue;
    // Words are only written where the form has a line for them.
    if (_saidInWords.hasMatch(f.label.en) && !lines.any((l) => _isWordsLine(l.text))) continue;
    if (notes != null && _cashTable.hasMatch(f.label.en)) continue;
    // One amount is written after "Rs.": a further "amount paid / received" is the same money again.
    if (amountPlaced && f.type != 'text' && _amountField.hasMatch(f.label.en)) continue;
    if (_isDatePiece(f.label.en)) continue;
    // With another amount field on the form, "... in words / in rupees" is the words line: written by code below.
    if (_saidInWords.hasMatch(f.label.en) && read.fields.any((o) => o != f && _amountField.hasMatch(o.label.en))) continue;
    final repeat = !seen.add(_fieldKey(f.label.en));
    // "Account number (second field)" is the model's own way of saying it listed one field twice.
    if (repeat && _listedAgain.hasMatch(f.label.en)) continue;

    // 1. The printed label: the line sharing most of the label's words (the shorter line on a tie).
    OcrLine? label;
    var best = 0.0;
    for (final l in lines) {
      if (used.contains(l)) continue;
      var s = _dice(f.label.en, l.text);
      // words run together by the reader ("AccOuntNumber")
      if (s < 0.5 && _bare(f.label.en).length >= 8 && _bare(l.text).contains(_bare(f.label.en))) s = 0.6;
      if (s < 0.7 && _misread(f.label.en, l.text)) s = 0.7;
      if (s < 0.5 && f.label.hi.length > 1 && l.text.contains(f.label.hi)) s = 0.6;
      if (s < 0.5 && _hindiMatch(f.label.hi, l.text) >= 0.65) s = 0.55;
      if (s > best) {
        best = s;
        label = l;
      }
    }

    // With a table of notes, the amount is the total at its foot (the right-hand copy of a two-part slip).
    if (notes != null && _amountField.hasMatch(f.label.en) && !_saidInWords.hasMatch(f.label.en)) {
      final totals = lines.where((l) => _totalLine.hasMatch(l.text)).toList()..sort((a, b) => b.left.compareTo(a.left));
      final slot = totals.isEmpty ? null : sheet.cellRight(totals.first, totals.first.top + totals.first.box.h / 2);
      if (slot != null) {
        used.add(totals.first);
        amountPlaced = true;
        out.add(f.copyWith(box: slot.box));
        continue;
      }
    }

    // An amount is written after the "Rs." or "₹" sign where the form has one with a line, not in a table headed
    // "Amount".
    if (_amountField.hasMatch(f.label.en) && !_saidInWords.hasMatch(f.label.en)) {
      final sign = lines.where((l) => !used.contains(l) && _rupeeSign.hasMatch(l.text) && l.text.trim().length < 12).firstOrNull;
      final slot = sign == null ? null : sheet.underline(sign, sign.bottom, {sign}, before: false);
      if (slot != null) {
        used.add(sign!);
        amountPlaced = true;
        out.add(f.copyWith(box: slot.box));
        continue;
      }
    }

    if (label == null || best < 0.5) {
      // A choice whose label is not printed (only its options are): the line holding two or more of the options.
      if (f.type == 'choice') {
        final hit = lines.where((l) => f.options.where((o) => l.text.toLowerCase().contains(o.en.toLowerCase())).length >= 2).firstOrNull;
        if (hit != null) {
          used.add(hit);
          out.add(f.copyWith(box: hit.box));
          continue;
        }
      }
      if (repeat) continue; // listed again, and nothing on the page to hold it
      // "Branch account number" after "Account number", with no print of its own: the same thing again.
      final words = _tokens(f.label.en);
      if (out.any((o) => _tokens(o.label.en).isNotEmpty && words.length > _tokens(o.label.en).length && words.containsAll(_tokens(o.label.en)))) {
        continue;
      }
      if (f.type == 'text') noLabel.add(f.id);
      unplaced.add(f.id);
      out.add(f);
      continue;
    }
    used.add(label);

    // 2. The label block: a Hindi translation printed right under it belongs to it, and is the Hindi label.
    var top = label.top, bottom = label.bottom;
    final lineH = label.box.h;
    for (final l in lines) {
      if (l == label || !_mostlyHindi(l.text) || _mostlyHindi(label.text)) continue;
      if ((l.left - label.left).abs() < 0.015 && l.top >= label.bottom - lineH * 0.2 && l.top - label.bottom < lineH * 1.5) {
        bottom = l.bottom;
        used.add(l);
        if (_hindiMatch(f.label.hi, l.text) >= 0.5) {
          final printed = Bilingual(f.label.en, l.text.trim());
          f = f.copyWith(label: printed, question: _ask(printed));
        }
        break;
      }
    }
    final own = {label, ...used.where((l) => l.top >= label!.top && l.bottom <= bottom)};

    // A date with its own printed DD MM YYYY slot: written over the slot.
    if (f.type == 'date') {
      final slot = lines
          .where((l) => sameRow(l, top - lineH, bottom + lineH))
          .map(_dateSlotOn)
          .nonNulls
          .where((b) => b.x > label!.left)
          .firstOrNull;
      if (slot != null) {
        out.add(f.copyWith(box: _inPage(slot.x - 0.005, slot.y - slot.h * 0.25, slot.w + 0.01, slot.h * 1.5), erase: true));
        continue;
      }
    }

    // A tick question: its boxes in the order the options were listed. When the count differs, nothing is guessed.
    if (f.options.length >= 2 || f.type == 'text') {
      final ticks = sheet.ticksBeside(label);
      if (ticks.length >= 2) {
        // the print beside the boxes is what is really there: the model's options are often missing or short
        final name = Bilingual(_questionName(f.label.en), _questionName(f.label.hi));
        var found = _optionsByTicks(ticks, lines, name.hi) ?? _optionsByTicks(ticks, lines, name.en);
        if (found == null && f.options.length == ticks.length) found = ([for (final o in f.options) _printedOption(o.hi)], ticks);
        if (found != null) {
          final (options, boxes) = found;
          final top = boxes.map((t) => t.y).reduce((a, b) => a < b ? a : b), low = boxes.map((t) => t.y + t.h).reduce((a, b) => a > b ? a : b);
          out.add(f.copyWith(
              type: 'choice',
              label: name,
              question: _ask(name),
              options: options,
              box: _inPage(boxes.first.x, top, boxes.last.x + boxes.last.w - boxes.first.x, low - top),
              optionBoxes: {for (var i = 0; i < boxes.length; i++) options[i].en: boxes[i]}));
          continue;
        }
        if (f.type == 'choice') {
          unplaced.add(f.id);
          out.add(f);
          continue;
        }
      }
    }

    // 3. The ruled lines: digit boxes, a blank line, or an empty table cell.
    final mid = label.top + lineH / 2;
    final ruled = sheet.cells(label, bottom) ?? sheet.column(label) ?? sheet.underline(label, bottom, own) ?? sheet.cellRight(label, mid);
    if (ruled != null) {
      out.add(f.copyWith(box: ruled.box, cells: ruled.cells));
      continue;
    }

    // 4. No ruled lines here: the empty space to the right of the label up to the next printed text on the row, else
    //    to the left, else below. Short answers (numbers, codes, dates) get a box sized for them.
    final short = const {'pincode', 'date', 'ifsc', 'phone', 'aadhaar', 'number'}.contains(f.type);
    final want = short ? _expectedChars(f.type) * lineH / aspect * 2.0 : 1.0; // in page-x
    final row = lines.where((l) => l != label && sameRow(l, top, bottom) && !_isPlaceholder(l.text)).toList();
    final rightStops = row.where((l) => l.left >= label!.right - 0.005).map((l) => l.left);
    final start = label.right + 0.01;
    var end = rightStops.isEmpty ? textRight : rightStops.reduce((a, b) => a < b ? a : b) - 0.01;
    double x, w;
    // A choice printed as options on the label's row: the box spans the label and its options.
    final optionLines = f.type == 'choice'
        ? row.where((l) => l.left >= label!.left && f.options.any((o) => _tokens(l.text).contains(o.en.toLowerCase()))).toList()
        : const <OcrLine>[];
    final labelHasOption = f.type == 'choice' && f.options.any((o) => _tokens(label!.text).contains(o.en.toLowerCase()));
    if (optionLines.isNotEmpty || labelHasOption) {
      x = label.left;
      final far = [label.right, ...optionLines.map((l) => l.right)].reduce((a, b) => a > b ? a : b);
      w = far + 0.03 - x; // room for the last tick box
    } else if (end - start >= 0.04) {
      x = start;
      w = end - start < want ? end - start : want;
      if (rightStops.isNotEmpty && end - start < want * 1.5) w = end - start; // a bounded gap is used whole
    } else {
      final leftStops = row.where((l) => l.right <= label!.left + 0.005).map((l) => l.right);
      final from = leftStops.isEmpty ? textLeft : leftStops.reduce((a, b) => a > b ? a : b) + 0.01;
      if (label.left - 0.01 - from >= 0.04) {
        x = from;
        w = label.left - 0.01 - from;
      } else {
        // below the label
        x = label.left;
        w = want < textRight - label.left ? want : textRight - label.left;
        top = bottom + lineH * 0.2;
        bottom = top + lineH * 1.3;
      }
    }
    final centre = (top + bottom) / 2, half = ((bottom - top) / 2 > lineH * 0.9 ? (bottom - top) / 2 : lineH * 0.9);
    out.add(f.copyWith(box: _inPage(x, centre - half, w, half * 2)));
  }

  // A row of boxes with a known label that the model did not list (date, mobile, PAN, account number).
  for (final row in [...sheet.boxRows]..sort((a, b) => b.box.x.compareTo(a.box.x))) {
    if (out.any((f) => !unplaced.contains(f.id) && _overlap(f.box, row.box))) continue;
    final beside = [
      for (final l in lines)
        if (l.right < row.box.x + 0.004 && row.box.x - l.right < 0.2 && l.top < row.box.y + row.box.h && l.bottom > row.box.y - l.box.h) l
    ]..sort((a, b) => b.right.compareTo(a.right));
    for (final l in beside) {
      final kind = _boxKinds.where((k) => k.$1.hasMatch(l.text)).firstOrNull;
      if (kind == null) continue;
      final (_, id, type, en, hi) = kind;
      // listed by the model but not found in the print: this row of boxes is its place
      final lost = out.indexWhere((f) => unplaced.contains(f.id) && (f.type == type && type != 'number' || _tokens(f.label.en).containsAll(_tokens(en))));
      if (lost >= 0) {
        unplaced.remove(out[lost].id);
        out[lost] = out[lost].copyWith(box: row.box, cells: row.count);
        break;
      }
      if (out.any((f) => f.id == id || f.type == type && type != 'number' || _tokens(f.label.en).containsAll(_tokens(en)))) break;
      out.add(SkillField(
        id: id,
        type: type,
        label: Bilingual(en, hi),
        question: _ask(Bilingual(en, hi)),
        box: row.box,
        cells: row.count,
      ));
      break;
    }
  }

  // Mobile number, email and age, when printed with a place to write but not listed by the model.
  for (final (pattern, id, type, en, hi) in _oftenLeftOut) {
    final word = en.split(' ').first.toLowerCase();
    if (out.any((f) => f.type == type && type != 'number' || _tokens(f.label.en).contains(word))) continue;
    for (final l in lines) {
      if (used.contains(l) || l.text.length > 90 || !pattern.hasMatch(l.text) || _signature.hasMatch(l.text)) continue;
      final slot = sheet.cells(l, l.bottom) ?? sheet.underline(l, l.bottom, {l}, before: false) ?? sheet.cellRight(l, l.top + l.box.h / 2);
      // another answer's space (touching a neighbouring line's is fine)
      if (slot == null || out.any((f) => !unplaced.contains(f.id) && _covered(slot.box, f.box) > 0.4)) continue;
      used.add(l);
      final label = Bilingual(en, hi);
      // asked in the order of the page
      final at = out.indexWhere((f) => !unplaced.contains(f.id) && f.box.y > slot.box.y);
      out.insert(at < 0 ? out.length : at, SkillField(id: id, type: type, label: label, question: _ask(label), box: slot.box, cells: slot.cells));
      break;
    }
  }

  // A plain text field with no printed label was made up (a "bank name" from the logo). Names, dates and numbers are
  // kept even then: the model may word them differently from the print ("Amount to be paid"). Only trusted when the
  // page was read well, that is, most fields found their label.
  if (out.isNotEmpty && noLabel.length <= out.length * 0.4) {
    out.removeWhere((f) => noLabel.contains(f.id));
    unplaced.removeWhere(noLabel.contains);
  }

  // Worked out, not asked: today's date, and an amount written out in words.
  for (var i = 0; i < out.length; i++) {
    if (out[i].type == 'date' && RegExp(r'^\s*(date|dated|today.?s date)\s*[:.]?\s*$', caseSensitive: false).hasMatch(out[i].label.en)) {
      out[i] = out[i].copyWith(derive: const Derive(kind: 'today'));
    }
  }
  final amount = out.where((f) => _amountField.hasMatch(f.label.en) && !_saidInWords.hasMatch(f.label.en)).firstOrNull;
  if (amount != null && !out.any((f) => _saidInWords.hasMatch(f.label.en))) {
    for (final l in lines) {
      if (used.contains(l) || !_isWordsLine(l.text)) continue;
      var bottom = l.bottom;
      for (final other in lines) {
        if (other != l && _mostlyHindi(other.text) && (other.left - l.left).abs() < 0.015 && other.top >= l.top && other.top - l.bottom < l.box.h * 1.5) {
          bottom = other.bottom;
        }
      }
      final slot = sheet.underline(l, bottom, {l});
      if (slot == null) continue;
      out.add(SkillField(
        id: 'amount_words',
        type: 'text',
        label: const Bilingual('Rupees (in words)', 'रुपये (शब्दों में)'),
        box: slot.box,
        derive: Derive(from: amount.id, kind: 'words', bare: true, rupees: true),
      ));
      break;
    }
  }

  signature = signature || lines.any((l) => _signature.hasMatch(l.text));
  final steps = [
    ...read.handSteps,
    if (signature && read.handSteps.isEmpty)
      const HandStep('sign', Bilingual('Signature', 'हस्ताक्षर'), FormBox(0, 0, 1, 1), Bilingual('Sign the form yourself.', 'फ़ॉर्म पर खुद हस्ताक्षर कीजिए।')),
  ];
  return (read.withFields(out, handSteps: steps), unplaced);
}

/// The part of the page that has anything on it (print or ruled lines), with a margin, or null when that is most
/// of the page already. A small slip on a big sheet is cut out before it is read, so its print is not tiny.
FormBox? contentCrop(OcrPage page, [PageRules rules = const PageRules(), double mostOfPage = 0.7]) {
  var x1 = 1.0, y1 = 1.0, x2 = 0.0, y2 = 0.0;
  void add(double l, double t, double r, double b) {
    if (l < x1) x1 = l;
    if (t < y1) y1 = t;
    if (r > x2) x2 = r;
    if (b > y2) y2 = b;
  }

  for (final l in page.lines) {
    if (l.text.trim().length >= 3) add(l.left, l.top, l.right, l.bottom);
  }
  // not the edge of the paper itself, nor the edge of the table it lies on: a level line counts when an upright one
  // of the form joins it (blank lines elsewhere sit inside the print anyway)
  for (final h in rules.horizontal) {
    final joined = rules.vertical.any((v) => v.at > h.from - 0.01 && v.at < h.to + 0.01 && v.from <= h.at + 0.01 && v.to >= h.at - 0.01);
    // When only the border is being trimmed, any line that stops short of the edges is the form's own: a blank to
    // write on may run further right than all the print, and cutting it would cut the form
    final inside = mostOfPage > 0.9 && h.from > 0.02 && h.to < 0.98;
    if ((joined || inside) && h.at > 0.02 && h.at < 0.98) add(h.from, h.at, h.to, h.at);
  }
  for (final v in rules.vertical) {
    if (v.at > 0.02 && v.at < 0.98) add(v.at, v.from, v.at, v.to);
  }
  for (final t in rules.ticks) {
    add(t.x, t.y, t.x + t.w, t.y + t.h);
  }
  if (x2 <= x1 || y2 <= y1) return null;
  final mx = (x2 - x1) * 0.03 + 0.01, my = (y2 - y1) * 0.03 + 0.01;
  final box = _inPage(x1 - mx, y1 - my, x2 - x1 + mx * 2, y2 - y1 + my * 2);
  return box.w * box.h < mostOfPage ? box : null;
}
