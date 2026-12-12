// How answers sound when read aloud (port of public/js/say.js)
import 'format.dart';
import 'models.dart';

const _monthsEn = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const _monthsHi = ['जनवरी', 'फ़रवरी', 'मार्च', 'अप्रैल', 'मई', 'जून', 'जुलाई', 'अगस्त', 'सितंबर', 'अक्टूबर', 'नवंबर', 'दिसंबर'];

bool isAmount(FieldDef f) =>
    f.type == 'number' &&
    (RegExp(r'^(income|amount|deposit)$').hasMatch(f.id) ||
        RegExp('amount|income|rupees|deposit|salary|fee|राशि|आय|रुपये|जमा', caseSensitive: false).hasMatch(f.label.en));
bool _isAge(FieldDef f) => f.type == 'number' && (f.id == 'age' || RegExp(r'^age$|\bage\b|आयु|उम्र', caseSensitive: false).hasMatch(f.label.en));

String _indian(int n) {
  final s = '$n';
  if (s.length <= 3) return s;
  final last3 = s.substring(s.length - 3);
  var rest = s.substring(0, s.length - 3);
  final parts = <String>[];
  while (rest.length > 2) { parts.insert(0, rest.substring(rest.length - 2)); rest = rest.substring(0, rest.length - 2); }
  if (rest.isNotEmpty) parts.insert(0, rest);
  return '${parts.join(',')},$last3';
}

String spokenAmount(String value, String lang) {
  final n = int.tryParse(value) ?? 0;
  if (lang == 'hi') return '${_indian(n)} रुपये';
  final w = amountInWords(value, bare: true);
  return w != null ? '${w.toLowerCase()} rupees' : '$n rupees';
}

String spokenDate(String value, String lang) {
  final m = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(value);
  if (m == null) return value;
  final names = lang == 'hi' ? _monthsHi : _monthsEn;
  return '${int.parse(m[1]!)} ${names[int.parse(m[2]!) - 1]} ${m[3]}';
}

/// Words the phone voice reads badly, said the way a person would: "Rs." and "₹" become rupees
/// (the voice spells "Rs" as "R S"). Hindi lines get रुपये.
String speakable(String line) {
  final hindi = RegExp('[ऀ-ॿ]').hasMatch(line);
  final word = hindi ? 'रुपये' : 'rupees';
  return line
      .replaceAll(RegExp(r'\s*\((dd|day|दिन)[^)]*\)', caseSensitive: false), '')
      .replaceAllMapped(RegExp(r'\b(mobile|phone|account|aadhaar|flat|floor|house|pan|contact)\s+no\b\.?(?=\s|[,?!]|$)', caseSensitive: false), (m) => '${m[1]} number')
      .replaceAllMapped(RegExp(r'\(\s*(?:Rs\.?|₹|INR)\s*\)', caseSensitive: false), (_) => hindi ? '(रुपये में)' : 'in rupees')
      .replaceAllMapped(RegExp(r'(?:\bRs\.?|₹|\bINR\b)\s*(\d[\d,]*)', caseSensitive: false), (m) => '${m[1]} $word')
      .replaceAllMapped(RegExp(r'(?:\bRs\b\.?|₹|\bINR\b)', caseSensitive: false), (_) => word);
}

String spokenValue(FieldDef f, String value, String lang) {
  if (value.isEmpty) return '';
  if (isAmount(f)) return spokenAmount(value, lang);
  if (f.type == 'date') return spokenDate(value, lang);
  if (_isAge(f)) return '${int.tryParse(value) ?? value}';
  if (f.type == 'email') return value.replaceAll('@', ' at ').replaceAll('.', ' dot ');
  if (confirmTypes.contains(f.type)) return speakableDigits(value);
  if (f.type == 'choice') return localValue(f, value, lang);
  // A name written in English letters is spelled out, so the person can check it
  if ((f.type == 'name') && RegExp(r'^[A-Z .]+$').hasMatch(value)) return '${value.toLowerCase()}. ${value.replaceAll(' ', '').split('').join(', ')}';
  return value.toLowerCase();
}

/// A filled value read back as a sentence: "Your date of birth is 19 October 2003."
String spokenSentence(FieldDef f, String value, String lang) {
  final said = spokenValue(f, value, lang);
  if (lang == 'hi') return '${f.label.hi} है, $said।';
  final name = f.label.en.split(' ').map((w) => RegExp(r'^(Aadhaar|[A-Z]{2,}.*)$').hasMatch(w) ? w : w.toLowerCase()).join(' ');
  return '${isAmount(f) ? 'The' : 'Your'} $name is $said.';
}
