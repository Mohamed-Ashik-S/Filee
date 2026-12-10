/// Devanagari to English letters, for names and places on forms written in English.
///
/// AICore speech writes Hindi and some Hinglish in Devanagari ("इंफाल"), but the forms want BLOCK LETTERS
/// ("IMPHAL"). [toLatin] is the code converter: letter by letter, with the usual Hindi rule that drops the silent
/// "a" (राम -> ram, not rama). [translitCases] is the test set used to compare it with Gemini Nano.
library;

final _devanagari = RegExp(r'[ऀ-ॿ]');

bool hasDevanagari(String s) => _devanagari.hasMatch(s);

const _consonants = <String, String>{
  'क': 'k', 'ख': 'kh', 'ग': 'g', 'घ': 'gh', 'ङ': 'n',
  'च': 'ch', 'छ': 'chh', 'ज': 'j', 'झ': 'jh', 'ञ': 'n',
  'ट': 't', 'ठ': 'th', 'ड': 'd', 'ढ': 'dh', 'ण': 'n',
  'त': 't', 'थ': 'th', 'द': 'd', 'ध': 'dh', 'न': 'n',
  'प': 'p', 'फ': 'ph', 'ब': 'b', 'भ': 'bh', 'म': 'm',
  'य': 'y', 'र': 'r', 'ल': 'l', 'व': 'v', 'श': 'sh', 'ष': 'sh', 'स': 's', 'ह': 'h', 'ळ': 'l',
};

// With a nukta (़): क़ ख़ ग़ ज़ ड़ ढ़ फ़
const _nukta = <String, String>{'क': 'q', 'ख': 'kh', 'ग': 'gh', 'ज': 'z', 'ड': 'r', 'ढ': 'rh', 'फ': 'f'};

const _vowels = <String, String>{
  'अ': 'a', 'आ': 'a', 'इ': 'i', 'ई': 'i', 'उ': 'u', 'ऊ': 'u', 'ए': 'e', 'ऐ': 'ai', 'ओ': 'o', 'औ': 'au',
  'ऋ': 'ri', 'ऑ': 'o', 'ऍ': 'e',
};

const _signs = <String, String>{
  'ा': 'a', 'ि': 'i', 'ी': 'i', 'ु': 'u', 'ू': 'u', 'े': 'e', 'ै': 'ai', 'ो': 'o', 'ौ': 'au', 'ृ': 'ri', 'ॉ': 'o', 'ॅ': 'e',
};

const _digits = '०१२३४५६७८९';
const _virama = '्';
const _labials = {'p', 'ph', 'b', 'bh', 'm'};

/// One written syllable: consonants joined by virama, then a vowel ('' = the silent-able "a"), then n/h marks.
class _Akshara {
  final List<String> cons = [];
  String? vowel; // null: the inherent "a"; '' after a virama at the end
  String after = ''; // anusvara / chandrabindu / visarga
  bool get schwa => cons.isNotEmpty && vowel == null;
}

/// Converts Devanagari in [s] to English letters (lower case). Other characters are kept.
String toLatin(String s) {
  if (!hasDevanagari(s)) return s;
  final out = StringBuffer();
  final word = StringBuffer();
  for (final ch in s.split('')) {
    if (_devanagari.hasMatch(ch) && !_digits.contains(ch) && ch != '।' && ch != '॥') {
      word.write(ch);
    } else {
      out.write(_word(word.toString()));
      word.clear();
      final d = _digits.indexOf(ch);
      out.write(d >= 0 ? '$d' : (ch == '।' || ch == '॥' ? '.' : ch));
    }
  }
  out.write(_word(word.toString()));
  return out.toString();
}

String _word(String w) {
  if (w.isEmpty) return '';
  final syl = <_Akshara>[];
  _Akshara? cur;
  var joined = false; // the last consonant had a virama
  final chars = w.split('');
  for (var i = 0; i < chars.length; i++) {
    final ch = chars[i];
    if (_consonants.containsKey(ch)) {
      var latin = _consonants[ch]!;
      if (i + 1 < chars.length && chars[i + 1] == '़') {
        latin = _nukta[ch] ?? latin;
        i++;
      }
      if (cur != null && joined) {
        cur.cons.add(latin);
      } else {
        cur = _Akshara()..cons.add(latin);
        syl.add(cur);
      }
      joined = false;
    } else if (ch == _virama) {
      joined = true;
      if (i == chars.length - 1 && cur != null) cur.vowel = '';
    } else if (_signs.containsKey(ch)) {
      cur?.vowel = _signs[ch];
      joined = false;
    } else if (_vowels.containsKey(ch)) {
      cur = _Akshara()..vowel = _vowels[ch];
      syl.add(cur);
      joined = false;
    } else if (ch == 'ं' || ch == 'ँ') {
      cur?.after = 'n';
    } else if (ch == 'ः') {
      cur?.after = 'h';
    }
  }
  if (syl.isEmpty) return '';

  // Which inherent "a" sounds are silent: the last one (unless after a joined cluster, कृष्ण -> krishna), and one in
  // the middle after another inherent "a", when the next syllable is sounded (कमला -> kamla, अमरजीत -> amarjit, but
  // वाराणसी -> varanasi). Right to left.
  final silent = List<bool>.filled(syl.length, false);
  final last = syl.length - 1;
  if (syl.length > 1 && syl[last].schwa && syl[last].cons.length == 1 && syl[last].after.isEmpty) silent[last] = true;
  for (var i = last - 1; i >= 1; i--) {
    final a = syl[i];
    if (!a.schwa || a.after.isNotEmpty || a.cons.length > 1) continue;
    final next = syl[i + 1];
    final prev = syl[i - 1];
    final nextSounded = !silent[i + 1] && next.cons.length == 1;
    final prevPlainA = prev.vowel == null || prev.vowel == 'a' && prev.cons.isEmpty;
    if (nextSounded && prevPlainA && prev.after.isEmpty && !silent[i - 1]) silent[i] = true;
  }

  final b = StringBuffer();
  for (var i = 0; i < syl.length; i++) {
    final a = syl[i];
    var cons = a.cons.join();
    // व after a consonant sounds like w (ईश्वर -> ishwar).
    if (a.cons.length > 1 && a.cons.last == 'v') cons = '${a.cons.sublist(0, a.cons.length - 1).join()}w';
    // A silent "a" after y in the middle: जयपुर -> jaipur, not jaypur.
    if (cons == 'y' && silent[i] && i < syl.length - 1) cons = 'i';
    b.write(cons);
    b.write(a.vowel ?? (silent[i] ? '' : 'a'));
    if (a.after == 'n') {
      final next = i + 1 < syl.length && syl[i + 1].cons.isNotEmpty ? syl[i + 1].cons.first : '';
      // सिंह -> singh; before p, b, m: इंफाल -> imphal
      b.write(next == 'h' ? 'ng' : (_labials.contains(next) ? 'm' : 'n'));
    } else {
      b.write(a.after);
    }
  }
  return b.toString();
}

/// Fields written in English letters on our forms (all of them are English forms): names and free text.
bool wantsLatin(String fieldType) => fieldType == 'name' || fieldType == 'text';

final _latinOnly = RegExp(r"^[A-Za-z0-9 .,'/-]+$");

/// Chooses between the code converter's spelling and Gemini Nano's. Nano knows the usual spellings (लखनऊ -> Lucknow,
/// मेन रोड -> Main Road) but sometimes drops letters or swaps in a different name (आशिक -> Aak, तिरुचिरापल्ली ->
/// Trichy). A clerk can fix a spelling but not a lost name, so Nano's answer is kept only when it is plain English
/// letters and no word is much shorter than the letter-by-letter one (short capitals such as SBI are allowed).
String pickLatin(String code, String nano) {
  final n = nano.trim();
  if (n.isEmpty || !_latinOnly.hasMatch(n)) return code;
  List<String> words(String x) => x.split(RegExp(r'[\s,/-]+')).where((w) => w.isNotEmpty).toList();
  int letters(String x) => x.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').length;
  bool acronym(String w) => w.length <= 5 && w == w.toUpperCase();
  final cw = words(code), nw = words(n);
  if (cw.length == nw.length) {
    for (var i = 0; i < cw.length; i++) {
      if (!acronym(nw[i]) && letters(nw[i]) < 0.75 * letters(cw[i])) return code;
    }
  } else if (letters(n) < 0.75 * letters(code)) {
    return code;
  }
  return n;
}

/// A name or place said in Devanagari, and the English spellings a clerk would accept.
class TranslitCase {
  final String devanagari;
  final List<String> accepted; // upper case
  final String kind; // name, place, words
  const TranslitCase(this.devanagari, this.accepted, this.kind);

  bool accepts(String got) {
    final g = got.toUpperCase().replaceAll(RegExp(r'[^A-Z ]'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
    return accepted.contains(g);
  }
}

const translitCases = <TranslitCase>[
  TranslitCase('सुनीता देवी', ['SUNITA DEVI', 'SUNEETA DEVI'], 'name'),
  TranslitCase('रामेश्वर प्रसाद', ['RAMESHWAR PRASAD'], 'name'),
  TranslitCase('राजेश कुमार', ['RAJESH KUMAR'], 'name'),
  TranslitCase('मोहम्मद आशिक', ['MOHAMMAD ASHIK', 'MOHAMMED ASHIK', 'MOHAMED ASHIK', 'MUHAMMAD ASHIK', 'MOHAMMAD ASHIQ', 'MOHAMMED ASHIQ'], 'name'),
  TranslitCase('कमला देवी', ['KAMLA DEVI', 'KAMALA DEVI'], 'name'),
  TranslitCase('सीता राम', ['SITA RAM', 'SEETA RAM', 'SEETHA RAM', 'SITARAM'], 'name'),
  TranslitCase('पूजा शर्मा', ['POOJA SHARMA', 'PUJA SHARMA'], 'name'),
  TranslitCase('गुरप्रीत सिंह', ['GURPREET SINGH', 'GURPRIT SINGH'], 'name'),
  TranslitCase('अमरजीत कौर', ['AMARJEET KAUR', 'AMARJIT KAUR'], 'name'),
  TranslitCase('लक्ष्मी', ['LAKSHMI', 'LAXMI'], 'name'),
  TranslitCase('कृष्ण कुमार', ['KRISHNA KUMAR', 'KRISHAN KUMAR'], 'name'),
  TranslitCase('सुरेश यादव', ['SURESH YADAV'], 'name'),
  TranslitCase('अनीता गुप्ता', ['ANITA GUPTA', 'ANEETA GUPTA'], 'name'),
  TranslitCase('विजय लक्ष्मी', ['VIJAY LAKSHMI', 'VIJAYA LAKSHMI', 'VIJAYALAKSHMI', 'VIJAY LAXMI'], 'name'),
  TranslitCase('रामासामी', ['RAMASAMY', 'RAMASAMI', 'RAMASWAMY'], 'name'),
  TranslitCase('इबोम्चा सिंह', ['IBOMCHA SINGH'], 'name'),
  TranslitCase('मनोज तिवारी', ['MANOJ TIWARI', 'MANOJ TIVARI'], 'name'),
  TranslitCase('अर्जुन', ['ARJUN'], 'name'),
  TranslitCase('इम्फाल', ['IMPHAL'], 'place'),
  TranslitCase('इंफाल', ['IMPHAL'], 'place'),
  TranslitCase('चेन्नई', ['CHENNAI'], 'place'),
  TranslitCase('तिरुचिरापल्ली', ['TIRUCHIRAPALLI', 'TIRUCHIRAPPALLI'], 'place'),
  TranslitCase('जयपुर', ['JAIPUR'], 'place'),
  TranslitCase('अजमेर', ['AJMER'], 'place'),
  TranslitCase('पटना', ['PATNA'], 'place'),
  TranslitCase('लखनऊ', ['LUCKNOW'], 'place'),
  TranslitCase('मुंबई', ['MUMBAI'], 'place'),
  TranslitCase('दिल्ली', ['DELHI'], 'place'),
  TranslitCase('कोलकाता', ['KOLKATA'], 'place'),
  TranslitCase('बेंगलुरु', ['BENGALURU', 'BANGALORE'], 'place'),
  TranslitCase('वाराणसी', ['VARANASI'], 'place'),
  TranslitCase('भोपाल', ['BHOPAL'], 'place'),
  TranslitCase('इंदौर', ['INDORE'], 'place'),
  TranslitCase('गुवाहाटी', ['GUWAHATI'], 'place'),
  TranslitCase('शिलांग', ['SHILLONG'], 'place'),
  TranslitCase('मणिपुर', ['MANIPUR'], 'place'),
  TranslitCase('थौबल', ['THOUBAL'], 'place'),
  TranslitCase('चुराचांदपुर', ['CHURACHANDPUR'], 'place'),
  TranslitCase('सेनापति', ['SENAPATI'], 'place'),
  TranslitCase('मंगम', ['MANGAM'], 'place'),
  TranslitCase('आनंद नगर', ['ANAND NAGAR'], 'place'),
  TranslitCase('श्रीनगर', ['SRINAGAR'], 'place'),
  TranslitCase('राम नगर कॉलोनी', ['RAM NAGAR COLONY'], 'words'),
  TranslitCase('मेन रोड', ['MAIN ROAD'], 'words'),
  TranslitCase('एसबीआई', ['SBI'], 'words'),
  TranslitCase('गांधी चौक', ['GANDHI CHOWK', 'GANDHI CHAUK'], 'words'),
];
