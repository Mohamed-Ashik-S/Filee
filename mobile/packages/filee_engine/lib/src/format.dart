// Answer formatting and validation. Dart port of public/js/format.js, plus the checks the offline plan adds
// (Aadhaar checksum, PAN, masking of spoken numbers). Pure functions, no Flutter, no AI.

import 'skill.dart';
import 'translit.dart';

const _devDigits = '०१२३४५६७८९';

String toAsciiDigits(String s) {
  final b = StringBuffer();
  for (final ch in s.split('')) {
    final i = _devDigits.indexOf(ch);
    b.write(i >= 0 ? '$i' : ch);
  }
  return b.toString();
}

/// Spoken digits: English, Hindi in Devanagari, Hindi in Roman letters.
const Map<String, int> wordDigits = {
  'zero': 0, 'oh': 0, 'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, 'seven': 7, 'eight': 8, 'nine': 9,
  'shunya': 0, 'ek': 1, 'do': 2, 'teen': 3, 'char': 4, 'chaar': 4, 'paanch': 5, 'panch': 5, 'chhe': 6, 'che': 6, 'chhah': 6,
  'saat': 7, 'aath': 8, 'nau': 9,
  'शून्य': 0, 'ज़ीरो': 0, 'जीरो': 0, 'एक': 1, 'दो': 2, 'तीन': 3, 'चार': 4, 'पांच': 5, 'पाँच': 5,
  'छह': 6, 'छः': 6, 'छे': 6, 'छ': 6, 'सात': 7, 'आठ': 8, 'नौ': 9,
};

const Map<String, int> _multipliers = {
  'thousand': 1000, 'hazaar': 1000, 'hazar': 1000, 'हज़ार': 1000, 'हजार': 1000,
  'lakh': 100000, 'lakhs': 100000, 'lac': 100000, 'लाख': 100000,
  'crore': 10000000, 'करोड़': 10000000, 'करोड': 10000000,
};

const _repeaters = {'double', 'triple', 'डबल', 'ट्रिपल'};
final _tokenSplit = RegExp(r'[\s,.\-/:;]+');
final _allDigits = RegExp(r'^\d+$');
final _oneDigit = RegExp(r'^\d$');

List<String> _tokens(String text) => toAsciiDigits(text).toLowerCase().split(_tokenSplit).where((t) => t.isNotEmpty).toList();

/// "9 8 7 6", "double 5", "९८७६" -> "9876"
String digitsFrom(String text) {
  final t = _tokens(text);
  final out = StringBuffer();
  for (var i = 0; i < t.length; i++) {
    final w = t[i];
    if (_allDigits.hasMatch(w)) {
      out.write(w);
    } else if (_repeaters.contains(w)) {
      final times = (w == 'triple' || w == 'ट्रिपल') ? 3 : 2;
      final next = i + 1 < t.length ? t[i + 1] : null;
      String? d;
      if (next != null && _oneDigit.hasMatch(next)) {
        d = next;
      } else if (next != null && wordDigits.containsKey(next)) {
        d = '${wordDigits[next]}';
      }
      if (d != null) {
        out.write(d * times);
        i++;
      }
    } else if (wordDigits.containsKey(w)) {
      out.write(wordDigits[w]);
    }
  }
  return out.toString();
}

/// "9876" -> "9, 8, 7, 6" so a voice reads it digit by digit.
String speakableDigits(String value) => value.split('').join(', ');

const Map<String, int> _months = {
  'jan': 1, 'january': 1, 'feb': 2, 'february': 2, 'mar': 3, 'march': 3, 'apr': 4, 'april': 4, 'may': 5, 'jun': 6, 'june': 6,
  'jul': 7, 'july': 7, 'aug': 8, 'august': 8, 'sep': 9, 'sept': 9, 'september': 9, 'oct': 10, 'october': 10,
  'nov': 11, 'november': 11, 'dec': 12, 'december': 12,
  'जनवरी': 1, 'फरवरी': 2, 'फ़रवरी': 2, 'मार्च': 3, 'अप्रैल': 4, 'मई': 5, 'जून': 6, 'जुलाई': 7, 'अगस्त': 8,
  'सितंबर': 9, 'सितम्बर': 9, 'अक्टूबर': 10, 'अक्तूबर': 10, 'नवंबर': 11, 'नवम्बर': 11, 'दिसंबर': 12, 'दिसम्बर': 12,
};

String _pad2(int n) => n.toString().padLeft(2, '0');

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

bool _validDate(int? d, int? m, int? y) {
  if (d == null || m == null || y == null) return false;
  if (y < 1900 || y > 2100 || m < 1 || m > 12 || d < 1) return false;
  final dt = DateTime(y, m, d);
  return dt.year == y && dt.month == m && dt.day == d;
}

int _fullYear(int y, DateTime now) {
  if (y >= 100) return y;
  return y <= now.year % 100 ? 2000 + y : 1900 + y;
}

/// Returns "DD/MM/YYYY" or null.
String? parseDate(String text, [DateTime? now]) {
  now ??= DateTime.now();
  final t = toAsciiDigits(text)
      .toLowerCase()
      .replaceAllMapped(RegExp(r'(\d+)(st|nd|rd|th)\b'), (m) => m[1]!)
      .replaceAll(',', ' ');
  final ws = t.split(RegExp(r'[\s/.\-]+')).where((w) => w.isNotEmpty).toList();
  final monthWord = ws.cast<String?>().firstWhere((w) => _months.containsKey(w), orElse: () => null);
  final nums = RegExp(r'\d+').allMatches(t).map((m) => m[0]!).toList();

  int? d, m, y;
  if (monthWord != null) {
    m = _months[monthWord];
    final ints = nums.map(int.parse).toList();
    final yearIdx = nums.indexWhere((n) => n.length == 4);
    if (yearIdx >= 0) {
      y = ints[yearIdx];
      final rest = [for (var i = 0; i < ints.length; i++) if (i != yearIdx) ints[i]];
      d = rest.isEmpty ? null : rest.first;
    } else if (ints.length >= 2) {
      d = ints[0];
      y = _fullYear(ints[1], now);
    }
  } else if (nums.length >= 3) {
    d = int.parse(nums[0]);
    m = int.parse(nums[1]);
    y = _fullYear(int.parse(nums[2]), now);
  } else if (nums.length == 1 && nums[0].length == 8) {
    d = int.parse(nums[0].substring(0, 2));
    m = int.parse(nums[0].substring(2, 4));
    y = int.parse(nums[0].substring(4));
  } else {
    // spoken digits like "one five zero three one nine five zero"
    final ds = digitsFrom(text);
    if (ds.length == 8) {
      d = int.parse(ds.substring(0, 2));
      m = int.parse(ds.substring(2, 4));
      y = int.parse(ds.substring(4));
    }
  }
  if (!_validDate(d, m, y)) return null;
  return '${_pad2(d!)}/${_pad2(m!)}/$y';
}

String _parseAmount(String text) {
  var mult = 1;
  for (final w in _tokens(text)) {
    final x = _multipliers[w];
    if (x != null) mult = x;
  }
  final digits = digitsFrom(text.replaceAllMapped(RegExp(r'(\d),(?=\d{2,3}\b)'), (m) => m[1]!));
  if (digits.isEmpty) return '';
  if (mult > 1) return (BigInt.parse(digits) * BigInt.from(mult)).toString();
  return digits;
}

String _parsePhone(String text) {
  final d = digitsFrom(text);
  if (d.length == 12 && d.startsWith('91')) return d.substring(2);
  if (d.length == 11 && d.startsWith('0')) return d.substring(1);
  return d;
}

ChoiceOption? _matchOption(SkillField field, String text) {
  final q = text.trim().toLowerCase();
  if (q.isEmpty) return null;
  final opts = field.options;
  final qa = toAsciiDigits(q);
  if (_oneDigit.hasMatch(qa)) {
    final i = int.parse(qa) - 1;
    if (i >= 0 && i < opts.length) return opts[i];
  }
  // Exact match beats "answer contains option" beats "option contains answer"
  ChoiceOption? best;
  var bestScore = 0;
  for (final o in opts) {
    for (final n in [o.en, o.hi, ...o.aliases].map((s) => s.toLowerCase()).where((s) => s.isNotEmpty)) {
      var score = 0;
      if (q == n) {
        score = 1000;
      } else if (n.length > 2 && q.contains(n)) {
        score = 100 + n.length;
      } else if (q.length > 2 && n.contains(q)) {
        score = q.length;
      }
      if (score > bestScore) {
        best = o;
        bestScore = score;
      }
    }
  }
  return best;
}

/// "S B I N zero zero one two" -> "SBIN0012" (letters and spoken digits, spaces removed).
String spellOut(String text) =>
    _tokens(text).map((w) => wordDigits.containsKey(w) ? '${wordDigits[w]}' : w.replaceAll(RegExp(r'[^a-z0-9]'), '')).join().toUpperCase();

/// "ramesh at gmail dot com" -> "ramesh@gmail.com"
String parseEmail(String text) {
  var s = toAsciiDigits(text).toLowerCase().trim();
  if (!s.contains('@')) s = s.replaceAll(RegExp(r'\s+(?:at the rate(?: of)?|at|एट द रेट|एट)\s+'), '@');
  return s.replaceAll(RegExp(r'\s+(?:dot|डॉट|डाट)\s+'), '.').replaceAll(RegExp(r'\s+'), '').replaceAll(RegExp(r'[.,]+$'), '');
}

// ---- Identity number checks (offline plan section 5.7) ----

const _vd = [
  [0, 1, 2, 3, 4, 5, 6, 7, 8, 9], [1, 2, 3, 4, 0, 6, 7, 8, 9, 5], [2, 3, 4, 0, 1, 7, 8, 9, 5, 6], [3, 4, 0, 1, 2, 8, 9, 5, 6, 7],
  [4, 0, 1, 2, 3, 9, 5, 6, 7, 8], [5, 9, 8, 7, 6, 0, 4, 3, 2, 1], [6, 5, 9, 8, 7, 1, 0, 4, 3, 2], [7, 6, 5, 9, 8, 2, 1, 0, 4, 3],
  [8, 7, 6, 5, 9, 3, 2, 1, 0, 4], [9, 8, 7, 6, 5, 4, 3, 2, 1, 0],
];
const _vp = [
  [0, 1, 2, 3, 4, 5, 6, 7, 8, 9], [1, 5, 7, 6, 2, 8, 3, 0, 9, 4], [5, 8, 0, 3, 7, 9, 6, 1, 4, 2], [8, 9, 1, 6, 0, 4, 3, 5, 2, 7],
  [9, 4, 5, 3, 1, 2, 6, 8, 7, 0], [4, 2, 8, 6, 5, 7, 3, 9, 0, 1], [2, 7, 9, 3, 8, 0, 6, 4, 1, 5], [7, 0, 4, 6, 9, 1, 3, 2, 5, 8],
];
const _vinv = [0, 4, 3, 2, 1, 5, 6, 7, 8, 9];

/// True if the last digit is a correct Verhoeff check digit (Aadhaar uses this).
bool verhoeffValid(String digits) {
  if (!_allDigits.hasMatch(digits)) return false;
  var c = 0;
  final r = digits.split('').reversed.toList();
  for (var i = 0; i < r.length; i++) {
    c = _vd[c][_vp[i % 8][int.parse(r[i])]];
  }
  return c == 0;
}

/// The Verhoeff check digit to append to [digits].
int verhoeffCheckDigit(String digits) {
  var c = 0;
  final r = digits.split('').reversed.toList();
  for (var i = 0; i < r.length; i++) {
    c = _vd[c][_vp[(i + 1) % 8][int.parse(r[i])]];
  }
  return _vinv[c];
}

/// 12 digits, does not start with 0 or 1, correct check digit.
bool aadhaarValid(String digits) => RegExp(r'^[2-9]\d{11}$').hasMatch(digits) && verhoeffValid(digits);

/// PAN: 5 letters (4th = holder type), 4 digits, 1 letter.
bool panValid(String pan) => RegExp(r'^[A-Z]{3}[ABCFGHJLPT][A-Z]\d{4}[A-Z]$').hasMatch(pan);

// ---- Masking (principle 2: numbers never enter any AI model) ----

const _mask = '[number]';
final _wordChar = RegExp(r'[\p{L}\p{N}\p{M}]', unicode: true);
final _edge = RegExp(r'^[^\p{L}\p{N}\p{M}]+|[^\p{L}\p{N}\p{M}]+$', unicode: true);
final _numberish = RegExp(r'^[\d\-./,]+$');

String _leadingPunct(String s) {
  var i = 0;
  final chars = s.split('');
  while (i < chars.length && !_wordChar.hasMatch(chars[i])) {
    i++;
  }
  return chars.take(i).join();
}

String _trailingPunct(String s) {
  final chars = s.split('');
  var i = chars.length;
  while (i > 0 && !_wordChar.hasMatch(chars[i - 1])) {
    i--;
  }
  return chars.skip(i).join();
}

/// Replaces any run of four or more digits in [text], written or spoken ("nine eight seven six", "double five",
/// "९८७६", "नौ आठ दो पाँच"), with "[number]". Run on every piece of speech before it may reach a language model.
///
/// [onMask] receives what was masked (the user's own words, without surrounding punctuation), and [replacement]
/// replaces "[number]": maskNumberTokens() uses both to number the tokens and keep the originals on the phone.
String maskNumbers(String text, {void Function(String original)? onMask, String replacement = _mask}) {
  final out = StringBuffer();
  var run = <String>[];
  var runDigits = 0;

  void flush() {
    if (run.isEmpty) return;
    final trailing = <String>[];
    while (run.isNotEmpty && run.last.trim().isEmpty) {
      trailing.insert(0, run.removeLast());
    }
    if (runDigits >= 4) {
      // keep punctuation around the number: "(98765 43210)." -> "([number])."
      final lead = _leadingPunct(run.first);
      final trail = _trailingPunct(run.last);
      final body = run.join();
      onMask?.call(body.substring(lead.length, body.length - trail.length));
      out
        ..write(lead)
        ..write(replacement)
        ..write(trail);
    } else {
      run.forEach(out.write);
    }
    trailing.forEach(out.write);
    run = <String>[];
    runDigits = 0;
  }

  for (final m in RegExp(r'\s+|\S+').allMatches(text)) {
    final p = m[0]!;
    if (p.trim().isEmpty) {
      if (run.isNotEmpty) {
        run.add(p);
      } else {
        out.write(p);
      }
      continue;
    }
    final w = toAsciiDigits(p).toLowerCase().replaceAll(_edge, '');
    var n = -1;
    if (w.isNotEmpty && _numberish.hasMatch(w) && w.contains(RegExp(r'\d'))) {
      n = RegExp(r'\d').allMatches(w).length;
    } else if (wordDigits.containsKey(w) || _repeaters.contains(w)) {
      n = 1;
    }
    if (n < 0) {
      flush();
      out.write(p);
    } else {
      run.add(p);
      runDigits += n;
    }
  }
  flush();
  return out.toString();
}

// ---- Validation ----

/// Types whose value is read back character by character and confirmed with yes / no.
const confirmTypes = {'phone', 'aadhaar', 'pincode', 'number', 'ifsc', 'pan'};

sealed class Checked {
  const Checked();
}

class Ok extends Checked {
  final String value;
  const Ok(this.value);
  @override
  bool operator ==(Object other) => other is Ok && other.value == value;
  @override
  int get hashCode => value.hashCode;
  @override
  String toString() => 'Ok($value)';
}

/// [error] is a message key, see Messages.
class Bad extends Checked {
  final String error;
  const Bad(this.error);
  @override
  bool operator ==(Object other) => other is Bad && other.error == error;
  @override
  int get hashCode => error.hashCode;
  @override
  String toString() => 'Bad($error)';
}

/// Validate and format one answer.
Checked validateAnswer(SkillField field, String? raw, [DateTime? now]) {
  now ??= DateTime.now();
  final text = (raw ?? '').trim();
  if (text.isEmpty) return const Bad('errEmpty');
  switch (field.type) {
    case 'date':
      final v = parseDate(text, now);
      if (v == null) return const Bad('errDate');
      if (RegExp('dob|birth', caseSensitive: false).hasMatch(field.id)) {
        final p = v.split('/').map(int.parse).toList();
        if (DateTime(p[2], p[1], p[0]).isAfter(_day(now))) return const Bad('errFuture');
      }
      return Ok(v);
    case 'phone':
      final v = _parsePhone(text);
      return RegExp(r'^[6-9]\d{9}$').hasMatch(v) ? Ok(v) : const Bad('errPhone');
    case 'aadhaar':
      final v = digitsFrom(text);
      if (!RegExp(r'^\d{12}$').hasMatch(v)) return const Bad('errAadhaar');
      if (!aadhaarValid(v)) return const Bad('errAadhaarCheck');
      return Ok(v);
    case 'pincode':
      final v = digitsFrom(text);
      return RegExp(r'^[1-9]\d{5}$').hasMatch(v) ? Ok(v) : const Bad('errPincode');
    case 'email':
      final v = parseEmail(text);
      return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$').hasMatch(v) ? Ok(v) : const Bad('errEmail');
    case 'ifsc':
      final v = spellOut(text);
      return RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(v) ? Ok(v) : const Bad('errIfsc');
    case 'pan':
      final v = spellOut(text);
      return panValid(v) ? Ok(v) : const Bad('errPan');
    case 'number':
      final v = _parseAmount(text);
      return (v.isEmpty || v.length > 18) ? const Bad('errNumber') : Ok(v);
    case 'name':
      final v = toLatin(text) // our forms are in English: a Devanagari name goes in English letters
          .replaceAll(RegExp(r'[0-9०-९_@#$%^*=+<>{}\[\]|\\~`"]'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim()
          .toUpperCase();
      return (v.length < 2 || !RegExp(r'\p{L}', unicode: true).hasMatch(v)) ? const Bad('errName') : Ok(v);
    case 'choice':
      final o = _matchOption(field, text);
      return o == null ? const Bad('errChoice') : Ok(o.en);
    default:
      // forms ask for BLOCK LETTERS, in English letters
      return Ok(toLatin(text).replaceAll(RegExp(r'\s+'), ' ').toUpperCase());
  }
}

/// Age in whole years from "DD/MM/YYYY", or null if it cannot be worked out.
int? ageFromDob(String? dob, [DateTime? now]) {
  now ??= DateTime.now();
  final m = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(dob ?? '');
  if (m == null) return null;
  final d = int.parse(m[1]!), mo = int.parse(m[2]!), y = int.parse(m[3]!);
  var age = now.year - y;
  if (now.month < mo || (now.month == mo && now.day < d)) age -= 1;
  return (age >= 0 && age <= 130) ? age : null;
}

const _ones = ['', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine', 'Ten', 'Eleven', 'Twelve',
  'Thirteen', 'Fourteen', 'Fifteen', 'Sixteen', 'Seventeen', 'Eighteen', 'Nineteen'];
const _tens = ['', '', 'Twenty', 'Thirty', 'Forty', 'Fifty', 'Sixty', 'Seventy', 'Eighty', 'Ninety'];
String _below100(int n) => n < 20 ? _ones[n] : '${_tens[n ~/ 10]}${n % 10 != 0 ? ' ${_ones[n % 10]}' : ''}';
String _below1000(int n) => n >= 100 ? '${_ones[n ~/ 100]} Hundred${n % 100 != 0 ? ' ${_below100(n % 100)}' : ''}' : _below100(n);

/// 50000 -> "FIFTY THOUSAND RUPEES ONLY" (Indian system: thousand, lakh, crore). null if not a sensible amount.
/// bare: the form already prints "Rupees" and "Only" around the blank. rupees: still add "Rupees" after the amount.
String? amountInWords(String? value, {bool bare = false, bool rupees = false}) {
  final n = int.tryParse(value ?? '');
  if (n == null || n <= 0 || n >= 10000000000) return null;
  final parts = <String>[];
  final crore = n ~/ 10000000;
  final lakh = (n % 10000000) ~/ 100000;
  final thousand = (n % 100000) ~/ 1000;
  final rest = n % 1000;
  if (crore != 0) parts.add('${_below1000(crore)} Crore');
  if (lakh != 0) parts.add('${_below100(lakh)} Lakh');
  if (thousand != 0) parts.add('${_below100(thousand)} Thousand');
  if (rest != 0) parts.add(_below1000(rest));
  final words = parts.join(' ');
  return (bare ? (rupees ? '$words Rupees' : words) : '$words Rupees Only').toUpperCase();
}

String todayDdMmYyyy([DateTime? now]) {
  now ??= DateTime.now();
  return '${_pad2(now.day)}/${_pad2(now.month)}/${now.year}';
}

/// Text shown to the person and drawn on the form.
String displayValue(SkillField field, String? value) {
  if (value == null || value.isEmpty) return '';
  switch (field.type) {
    case 'aadhaar':
      return value.replaceAllMapped(RegExp(r'(\d{4})(?=\d)'), (m) => '${m[1]} ');
    case 'phone':
      return value.replaceAllMapped(RegExp(r'(\d{5})(?=\d)'), (m) => '${m[1]} ');
    default:
      return value;
  }
}

/// Choice answers are stored in English; show the Hindi label when the UI is in Hindi.
String localValue(SkillField field, String? value, Lang lang) {
  if (field.type == 'choice' && lang == Lang.hi) {
    for (final o in field.options) {
      if (o.en == value) return o.hi;
    }
  }
  return displayValue(field, value);
}
