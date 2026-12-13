/// Writing the answers on the form in Hindi, only when the person asks for it. The stored answers stay as they were
/// given (and checked); this is what goes on the paper. Names and words are converted by the on-device model and
/// accepted by [pickHindi]; amounts in words are written by code.
library;

import 'skill.dart';

/// "write it in Hindi" (true), "write it in English" (false), or null when the sentence is about something else.
bool? hindiFillCommand(String text) {
  final t = text.toLowerCase().replaceAll(RegExp(r'[.,!?।]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  final m = RegExp(r'^(?:please )?(?:write|fill)(?: (?:it|this|them|that|the form|my answers|everything))*(?: in)? (hindi|english)(?: please)?$')
      .firstMatch(t);
  if (m != null) return m[1] == 'hindi';
  if (RegExp(r'^(इसे )?(फ़ॉर्म )?हि(?:ं|न्)दी में (लिखो|लिखें|लिखिए|भरो|भरें|भरिए)$').hasMatch(t)) return true;
  return null;
}

/// The answers the model has to write in Hindi: names and words that are typed out on the form. Numbers, dates and
/// codes stay as they are, tick boxes are ticked, and rows of one-letter boxes keep English letters (a Hindi letter
/// with its vowel signs does not fit one box).
bool needsHindi(SkillField field, String value) =>
    field.derive == null &&
    (field.type == 'name' || field.type == 'text') &&
    field.cells == null &&
    RegExp('[A-Za-z]').hasMatch(value);

/// The model's Hindi, or null when it is not usable: it must be Devanagari without English words, and every number
/// in the answer must still be there.
String? pickHindi(String english, String said) {
  var s = said.trim();
  for (var d = 0; d < 10; d++) {
    s = s.replaceAll(String.fromCharCode(0x0966 + d), '$d');
  }
  if (!RegExp(r'[ऀ-ॿ]').hasMatch(s) || RegExp('[A-Za-z]').hasMatch(s) || s.length > english.length * 3 + 20) return null;
  List<String> numbers(String x) => [for (final m in RegExp(r'\d+').allMatches(x)) m[0]!];
  return numbers(s).join(',') == numbers(english).join(',') ? s : null;
}

const _upTo99 = [
  'शून्य', 'एक', 'दो', 'तीन', 'चार', 'पाँच', 'छह', 'सात', 'आठ', 'नौ',
  'दस', 'ग्यारह', 'बारह', 'तेरह', 'चौदह', 'पंद्रह', 'सोलह', 'सत्रह', 'अठारह', 'उन्नीस',
  'बीस', 'इक्कीस', 'बाईस', 'तेईस', 'चौबीस', 'पच्चीस', 'छब्बीस', 'सत्ताईस', 'अट्ठाईस', 'उनतीस',
  'तीस', 'इकतीस', 'बत्तीस', 'तैंतीस', 'चौंतीस', 'पैंतीस', 'छत्तीस', 'सैंतीस', 'अड़तीस', 'उनतालीस',
  'चालीस', 'इकतालीस', 'बयालीस', 'तैंतालीस', 'चौवालीस', 'पैंतालीस', 'छियालीस', 'सैंतालीस', 'अड़तालीस', 'उनचास',
  'पचास', 'इक्यावन', 'बावन', 'तिरपन', 'चौवन', 'पचपन', 'छप्पन', 'सत्तावन', 'अट्ठावन', 'उनसठ',
  'साठ', 'इकसठ', 'बासठ', 'तिरसठ', 'चौंसठ', 'पैंसठ', 'छियासठ', 'सड़सठ', 'अड़सठ', 'उनहत्तर',
  'सत्तर', 'इकहत्तर', 'बहत्तर', 'तिहत्तर', 'चौहत्तर', 'पचहत्तर', 'छिहत्तर', 'सतहत्तर', 'अठहत्तर', 'उनासी',
  'अस्सी', 'इक्यासी', 'बयासी', 'तिरासी', 'चौरासी', 'पचासी', 'छियासी', 'सत्तासी', 'अट्ठासी', 'नवासी',
  'नब्बे', 'इक्यानवे', 'बानवे', 'तिरानवे', 'चौरानवे', 'पचानवे', 'छियानवे', 'सत्तानवे', 'अट्ठानवे', 'निन्यानवे',
];

/// 25000 -> "पच्चीस हज़ार". Null when [value] is not a whole number.
String? hindiNumberWords(String value) {
  final n = int.tryParse(value.replaceAll(RegExp(r'[,\s]'), ''));
  if (n == null || n < 0) return null;
  if (n == 0) return _upTo99[0];
  String say(int n) => [
        if (n >= 10000000) '${say(n ~/ 10000000)} करोड़',
        if (n % 10000000 >= 100000) '${_upTo99[n % 10000000 ~/ 100000]} लाख',
        if (n % 100000 >= 1000) '${_upTo99[n % 100000 ~/ 1000]} हज़ार',
        if (n % 1000 >= 100) '${_upTo99[n % 1000 ~/ 100]} सौ',
        if (n % 100 > 0) _upTo99[n % 100],
      ].join(' ');
  return say(n);
}

/// What goes on the form when Hindi was asked for: [values] with the converted answers ([hindi], by field id), tick
/// options without a printed box in their Hindi name, and amounts in words written in Hindi.
Map<String, String> hindiValues(FormSkill form, Map<String, String> values, Map<String, String> hindi) {
  final out = {...values};
  for (final f in form.fields) {
    final v = values[f.id];
    if (v == null) continue;
    final d = f.derive;
    if (d != null) {
      if (d.kind != 'words') continue;
      final words = hindiNumberWords(values[d.from] ?? '');
      if (words != null) out[f.id] = '${d.rupees && !d.bare ? 'रुपये ' : ''}$words${d.bare ? '' : ' मात्र'}';
    } else if (f.type == 'choice' && !f.optionBoxes.containsKey(v)) {
      final o = f.options.where((o) => o.en == v).firstOrNull;
      if (o != null && o.hi.isNotEmpty && f.cells == null) out[f.id] = o.hi;
    } else if (hindi[f.id] != null) {
      out[f.id] = hindi[f.id]!;
    }
  }
  return out;
}
