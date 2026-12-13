// Answer parsing and checking: a Dart port of public/js/format.js (same rules, same results).
import 'models.dart';

const _devDigits = '०१२३४५६७८९';
String toAsciiDigits(String s) => s.replaceAllMapped(RegExp('[०-९]'), (m) => '${_devDigits.indexOf(m[0]!)}');

const Map<String, int> _wordDigits = {
  'zero': 0, 'oh': 0, 'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, 'seven': 7, 'eight': 8, 'nine': 9,
  'shunya': 0, 'ek': 1, 'do': 2, 'teen': 3, 'char': 4, 'chaar': 4, 'paanch': 5, 'panch': 5, 'chhe': 6, 'che': 6, 'chhah': 6, 'saat': 7, 'aath': 8, 'nau': 9,
  'शून्य': 0, 'ज़ीरो': 0, 'जीरो': 0, 'एक': 1, 'दो': 2, 'तीन': 3, 'चार': 4, 'पांच': 5, 'पाँच': 5,
  'छह': 6, 'छः': 6, 'छे': 6, 'छ': 6, 'सात': 7, 'आठ': 8, 'नौ': 9,
};
const Map<String, int> _multipliers = {
  'thousand': 1000, 'hazaar': 1000, 'hazar': 1000, 'हज़ार': 1000, 'हजार': 1000,
  'lakh': 100000, 'lakhs': 100000, 'lac': 100000, 'लाख': 100000,
  'crore': 10000000, 'करोड़': 10000000, 'करोड': 10000000,
};

List<String> _tokens(String text) =>
    toAsciiDigits(text).toLowerCase().split(RegExp(r'[\s,.\-/:;]+')).where((w) => w.isNotEmpty).toList();

/// "9 8 7 6", "double 5", "९८७६" -> "9876"
String digitsFrom(String text) {
  final t = _tokens(text);
  final out = StringBuffer();
  for (var i = 0; i < t.length; i++) {
    final w = t[i];
    if (RegExp(r'^\d+$').hasMatch(w)) { out.write(w); continue; }
    if (w == 'double' || w == 'triple' || w == 'डबल' || w == 'ट्रिपल') {
      final times = (w == 'triple' || w == 'ट्रिपल') ? 3 : 2;
      final next = i + 1 < t.length ? t[i + 1] : '';
      final d = RegExp(r'^\d$').hasMatch(next) ? next : (_wordDigits.containsKey(next) ? '${_wordDigits[next]}' : null);
      if (d != null) { out.write(d * times); i++; }
      continue;
    }
    if (_wordDigits.containsKey(w)) out.write(_wordDigits[w]);
  }
  return out.toString();
}

String speakableDigits(String value) => value.split('').join(', ');

const Map<String, int> _months = {
  'jan': 1, 'january': 1, 'feb': 2, 'february': 2, 'mar': 3, 'march': 3, 'apr': 4, 'april': 4, 'may': 5, 'jun': 6, 'june': 6,
  'jul': 7, 'july': 7, 'aug': 8, 'august': 8, 'sep': 9, 'sept': 9, 'september': 9, 'oct': 10, 'october': 10,
  'nov': 11, 'november': 11, 'dec': 12, 'december': 12,
  'जनवरी': 1, 'फरवरी': 2, 'फ़रवरी': 2, 'मार्च': 3, 'अप्रैल': 4, 'मई': 5, 'जून': 6, 'जुलाई': 7, 'अगस्त': 8,
  'सितंबर': 9, 'सितम्बर': 9, 'अक्टूबर': 10, 'अक्तूबर': 10, 'नवंबर': 11, 'नवम्बर': 11, 'दिसंबर': 12, 'दिसम्बर': 12,
};

String _pad(int n, [int len = 2]) => '$n'.padLeft(len, '0');

bool _validDate(int? d, int? m, int? y) {
  if (d == null || m == null || y == null) return false;
  if (!(y >= 1900 && y <= 2100 && m >= 1 && m <= 12 && d >= 1)) return false;
  final dt = DateTime(y, m, d);
  return dt.year == y && dt.month == m && dt.day == d;
}

int _fullYear(int y, DateTime now) => y >= 100 ? y : (y <= now.year % 100 ? 2000 + y : 1900 + y);

/// "DD/MM/YYYY" or null
String? parseDate(String text, [DateTime? now]) {
  now ??= DateTime.now();
  final t = toAsciiDigits(text).toLowerCase().replaceAllMapped(RegExp(r'(\d+)(st|nd|rd|th)\b'), (m) => m[1]!).replaceAll(',', ' ');
  final ws = t.split(RegExp(r'[\s/.\-]+')).where((w) => w.isNotEmpty).toList();
  final monthWord = ws.firstWhere((w) => _months.containsKey(w), orElse: () => '');
  final nums = RegExp(r'\d+').allMatches(t).map((m) => m[0]!).toList();
  int? d, m, y;
  if (monthWord.isNotEmpty) {
    m = _months[monthWord];
    final ints = nums.map(int.parse).toList();
    final yearIdx = nums.indexWhere((n) => n.length == 4);
    if (yearIdx >= 0) {
      y = ints[yearIdx];
      for (var i = 0; i < ints.length; i++) { if (i != yearIdx) { d = ints[i]; break; } }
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
    final ds = digitsFrom(text);
    if (ds.length == 8) {
      d = int.parse(ds.substring(0, 2)); m = int.parse(ds.substring(2, 4)); y = int.parse(ds.substring(4));
    }
  }
  if (!_validDate(d, m, y)) return null;
  return '${_pad(d!)}/${_pad(m!)}/$y';
}

String _parseAmount(String text) {
  final t = _tokens(text);
  var mult = 1;
  for (final w in t) { if (_multipliers.containsKey(w)) mult = _multipliers[w]!; }
  final digits = digitsFrom(text.replaceAllMapped(RegExp(r'(\d),(?=\d{2,3}\b)'), (m) => m[1]!));
  if (digits.isEmpty) return '';
  if (mult > 1) return '${(BigInt.parse(digits) * BigInt.from(mult))}';
  return digits;
}

String _parsePhone(String text) {
  var d = digitsFrom(text);
  if (d.length == 12 && d.startsWith('91')) d = d.substring(2);
  else if (d.length == 11 && d.startsWith('0')) d = d.substring(1);
  return d;
}

OptionDef? _matchOption(FieldDef field, String text) {
  final q = text.trim().toLowerCase();
  if (q.isEmpty) return null;
  final opts = field.options ?? const [];
  final qa = toAsciiDigits(q);
  if (RegExp(r'^\d$').hasMatch(qa)) {
    final i = int.parse(qa) - 1;
    if (i >= 0 && i < opts.length) return opts[i];
  }
  OptionDef? best;
  var bestScore = 0;
  for (final o in opts) {
    for (final n in [o.en, o.hi, ...o.aliases].map((s) => s.toLowerCase())) {
      var score = 0;
      if (q == n) score = 1000;
      else if (n.length > 2 && q.contains(n)) score = 100 + n.length;
      else if (q.length > 2 && n.contains(q)) score = q.length;
      if (score > bestScore) { best = o; bestScore = score; }
    }
  }
  return best;
}

/// "S B I N zero zero one two" -> "SBIN0012"
String spellOut(String text) => _tokens(text)
    .map((w) => _wordDigits.containsKey(w) ? '${_wordDigits[w]}' : w.replaceAll(RegExp('[^a-z0-9]'), ''))
    .join()
    .toUpperCase();

/// "ramesh at gmail dot com" -> "ramesh@gmail.com"
String parseEmail(String text) {
  var s = toAsciiDigits(text).toLowerCase().trim();
  if (!s.contains('@')) s = s.replaceAll(RegExp(r'\s+(?:at the rate(?: of)?|at|एट द रेट|एट)\s+'), '@');
  return s.replaceAll(RegExp(r'\s+(?:dot|डॉट|डाट)\s+'), '.').replaceAll(RegExp(r'\s+'), '').replaceAll(RegExp(r'[.,]+$'), '');
}

const confirmTypes = ['phone', 'aadhaar', 'pincode', 'number', 'ifsc'];

class Checked {
  final bool ok;
  final String value;
  final String error; // key, see reasons in agent_core.dart
  const Checked.ok(this.value) : ok = true, error = '';
  const Checked.bad(this.error) : ok = false, value = '';
}

/// Validate and format one answer
Checked validateAnswer(FieldDef field, String raw, [DateTime? now]) {
  now ??= DateTime.now();
  final text = raw.trim();
  if (text.isEmpty) return const Checked.bad('errEmpty');
  switch (field.type) {
    case 'date':
      final v = parseDate(text, now);
      if (v == null) return const Checked.bad('errDate');
      if (RegExp('dob|birth', caseSensitive: false).hasMatch(field.id)) {
        final p = v.split('/').map(int.parse).toList();
        if (DateTime(p[2], p[1], p[0]).isAfter(now)) return const Checked.bad('errFuture');
      }
      return Checked.ok(v);
    case 'phone':
      final v = _parsePhone(text);
      return RegExp(r'^[6-9]\d{9}$').hasMatch(v) ? Checked.ok(v) : const Checked.bad('errPhone');
    case 'aadhaar':
      final v = digitsFrom(text);
      return RegExp(r'^\d{12}$').hasMatch(v) ? Checked.ok(v) : const Checked.bad('errAadhaar');
    case 'pincode':
      final v = digitsFrom(text);
      return RegExp(r'^\d{6}$').hasMatch(v) ? Checked.ok(v) : const Checked.bad('errPincode');
    case 'email':
      final v = parseEmail(text);
      return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$').hasMatch(v) ? Checked.ok(v) : const Checked.bad('errEmail');
    case 'pan':
      final v = spellOut(text);
      return RegExp(r'^[A-Z]{5}[0-9]{4}[A-Z]$').hasMatch(v) ? Checked.ok(v) : const Checked.bad('errPan');
    case 'ifsc':
      final v = spellOut(text);
      return RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(v) ? Checked.ok(v) : const Checked.bad('errIfsc');
    case 'number':
      final v = _parseAmount(text);
      return (v.isEmpty || v.length > 18) ? const Checked.bad('errNumber') : Checked.ok(v);
    case 'name':
      final v = text.replaceAll(RegExp(r'[0-9०-९_@#$%^*=+<>{}\[\]|\\~`"]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim().toUpperCase();
      return (v.length < 2 || !RegExp(r'\p{L}', unicode: true).hasMatch(v)) ? const Checked.bad('errName') : Checked.ok(v);
    case 'choice':
      final o = _matchOption(field, text);
      return o == null ? const Checked.bad('errChoice') : Checked.ok(o.en);
    default:
      return Checked.ok(text.replaceAll(RegExp(r'\s+'), ' ').toUpperCase());
  }
}

int? ageFromDob(String? dob, [DateTime? now]) {
  now ??= DateTime.now();
  final m = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(dob ?? '');
  if (m == null) return null;
  final d = int.parse(m[1]!), mo = int.parse(m[2]!), y = int.parse(m[3]!);
  var age = now.year - y;
  if (now.month < mo || (now.month == mo && now.day < d)) age -= 1;
  return age >= 0 && age <= 130 ? age : null;
}

const _ones = ['', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine', 'Ten', 'Eleven', 'Twelve',
  'Thirteen', 'Fourteen', 'Fifteen', 'Sixteen', 'Seventeen', 'Eighteen', 'Nineteen'];
const _tens = ['', '', 'Twenty', 'Thirty', 'Forty', 'Fifty', 'Sixty', 'Seventy', 'Eighty', 'Ninety'];
String _below100(int n) => n < 20 ? _ones[n] : '${_tens[n ~/ 10]}${n % 10 != 0 ? ' ${_ones[n % 10]}' : ''}';
String _below1000(int n) => n >= 100 ? '${_ones[n ~/ 100]} Hundred${n % 100 != 0 ? ' ${_below100(n % 100)}' : ''}' : _below100(n);

/// 50000 -> "FIFTY THOUSAND RUPEES ONLY" (Indian system)
String? amountInWords(String value, {bool bare = false, bool rupees = false}) {
  final n = int.tryParse(value);
  if (n == null || n <= 0 || n >= 10000000000) return null;
  final parts = <String>[];
  final crore = n ~/ 10000000, lakh = (n % 10000000) ~/ 100000, thousand = (n % 100000) ~/ 1000, rest = n % 1000;
  if (crore > 0) parts.add('${_below1000(crore)} Crore');
  if (lakh > 0) parts.add('${_below100(lakh)} Lakh');
  if (thousand > 0) parts.add('${_below100(thousand)} Thousand');
  if (rest > 0) parts.add(_below1000(rest));
  final words = parts.join(' ');
  return (bare ? (rupees ? '$words Rupees' : words) : '$words Rupees Only').toUpperCase();
}

const _hindiNumbers = ['', 'एक', 'दो', 'तीन', 'चार', 'पाँच', 'छह', 'सात', 'आठ', 'नौ', 'दस', 'ग्यारह', 'बारह', 'तेरह', 'चौदह', 'पंद्रह', 'सोलह', 'सत्रह', 'अठारह', 'उन्नीस', 'बीस', 'इक्कीस', 'बाईस', 'तेईस', 'चौबीस', 'पच्चीस', 'छब्बीस', 'सत्ताईस', 'अट्ठाईस', 'उनतीस', 'तीस', 'इकतीस', 'बत्तीस', 'तैंतीस', 'चौंतीस', 'पैंतीस', 'छत्तीस', 'सैंतीस', 'अड़तीस', 'उनतालीस', 'चालीस', 'इकतालीस', 'बयालीस', 'तैंतालीस', 'चवालीस', 'पैंतालीस', 'छियालीस', 'सैंतालीस', 'अड़तालीस', 'उनचास', 'पचास', 'इक्यावन', 'बावन', 'तिरपन', 'चौवन', 'पचपन', 'छप्पन', 'सत्तावन', 'अट्ठावन', 'उनसठ', 'साठ', 'इकसठ', 'बासठ', 'तिरसठ', 'चौंसठ', 'पैंसठ', 'छियासठ', 'सड़सठ', 'अड़सठ', 'उनहत्तर', 'सत्तर', 'इकहत्तर', 'बहत्तर', 'तिहत्तर', 'चौहत्तर', 'पचहत्तर', 'छिहत्तर', 'सतहत्तर', 'अठहत्तर', 'उनासी', 'अस्सी', 'इक्यासी', 'बयासी', 'तिरासी', 'चौरासी', 'पचासी', 'छियासी', 'सत्तासी', 'अट्ठासी', 'नवासी', 'नब्बे', 'इक्यानवे', 'बानवे', 'तिरानवे', 'चौरानवे', 'पचानवे', 'छियानवे', 'सत्तानवे', 'अट्ठानवे', 'निन्यानवे'];

/// 15000 -> "पंद्रह हज़ार रुपये", for a form written in Hindi
String? hindiAmountInWords(String value, {bool bare = false}) {
  final n = int.tryParse(value);
  if (n == null || n <= 0 || n >= 10000000000) return null;
  final parts = <String>[];
  void part(int count, String unit) { if (count > 0 && count < 100) parts.add('${_hindiNumbers[count]} $unit'); else if (count >= 100) parts.add('${hindiAmountInWords('$count', bare: true)!.replaceAll(' रुपये', '')} $unit'); }
  part(n ~/ 10000000, 'करोड़');
  part((n % 10000000) ~/ 100000, 'लाख');
  part((n % 100000) ~/ 1000, 'हज़ार');
  part((n % 1000) ~/ 100, 'सौ');
  if (n % 100 > 0) parts.add(_hindiNumbers[n % 100]);
  return '${parts.join(' ')} रुपये${bare ? '' : ' मात्र'}';
}

/// The Indian tax year (April to March) a date falls in: "2026-27"
String taxYear([DateTime? now]) {
  now ??= DateTime.now();
  final start = now.month >= 4 ? now.year : now.year - 1;
  return '$start-${_pad((start + 1) % 100)}';
}

String todayDdMmYyyy([DateTime? now]) {
  now ??= DateTime.now();
  return '${_pad(now.day)}/${_pad(now.month)}/${now.year}';
}

String displayValue(FieldDef f, String? value) {
  if (value == null || value.isEmpty) return '';
  if (f.type == 'aadhaar') return value.replaceAllMapped(RegExp(r'(\d{4})(?=\d)'), (m) => '${m[1]} ');
  if (f.type == 'phone') return value.replaceAllMapped(RegExp(r'(\d{5})(?=\d)'), (m) => '${m[1]} ');
  return value;
}

String localValue(FieldDef f, String? value, String lang) {
  if (f.type == 'choice' && lang == 'hi') {
    for (final o in f.options ?? const <OptionDef>[]) { if (o.en == value) return o.hi; }
  }
  return displayValue(f, value);
}

String _clean(String s) => toAsciiDigits(s).toLowerCase().replaceAll(RegExp(r'''[.,!?।"'’]'''), '').replaceAll(RegExp(r'\s+'), ' ').trim();

const Map<String, List<String>> _commands = {
  'yes': ['yes', 'yeah', 'yep', 'correct', 'right', 'ok', 'okay', 'confirm', 'confirmed', 'done', 'submit', 'all correct', 'that is correct', 'thats correct', 'haan', 'han', 'ha', 'sahi', 'theek', 'theek hai', 'हाँ', 'हां', 'हा', 'जी हाँ', 'जी हां', 'सही', 'ठीक', 'ठीक है', 'सब सही', 'पक्का', 'कन्फर्म'],
  'no': ['no', 'nope', 'wrong', 'incorrect', 'not correct', 'nahi', 'nahin', 'galat', 'नहीं', 'नही', 'गलत', 'ग़लत', 'नहीं नहीं'],
};

String? parseCommand(String text) {
  final c = _clean(text);
  if (c.isEmpty) return null;
  for (final e in _commands.entries) { if (e.value.contains(c)) return e.key; }
  return null;
}
