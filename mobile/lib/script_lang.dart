// Which language a reply is in, read from its letters, so the phone speaks it with the right voice.
// Wispr Flow types whatever language the person speaks, the model replies in that language, and
// this picks the voice. A plain check of the letters, so it can't guess wrong the way a model can.
// Devanagari is read as Hindi (Marathi and Nepali share it) and Bengali letters as Bengali
// (Assamese shares them): the Hindi and Bengali voices read those well enough.

class _Script {
  final int from, to; // Unicode block
  final String locale; // voice for it
  const _Script(this.from, this.to, this.locale);
}

const _scripts = [
  _Script(0x0900, 0x097F, 'hi-IN'), // Devanagari
  _Script(0x0980, 0x09FF, 'bn-IN'), // Bengali
  _Script(0x0A00, 0x0A7F, 'pa-IN'), // Gurmukhi
  _Script(0x0A80, 0x0AFF, 'gu-IN'), // Gujarati
  _Script(0x0B00, 0x0B7F, 'or-IN'), // Odia
  _Script(0x0B80, 0x0BFF, 'ta-IN'), // Tamil
  _Script(0x0C00, 0x0C7F, 'te-IN'), // Telugu
  _Script(0x0C80, 0x0CFF, 'kn-IN'), // Kannada
  _Script(0x0D00, 0x0D7F, 'ml-IN'), // Malayalam
];

const englishLocale = 'en-IN';
const hindiLocale = 'hi-IN';

/// Names of the languages, for the note when the phone has no voice for one
const localeNames = {
  'hi-IN': ('Hindi', 'हिंदी'),
  'bn-IN': ('Bengali', 'बांग्ला'),
  'pa-IN': ('Punjabi', 'पंजाबी'),
  'gu-IN': ('Gujarati', 'गुजराती'),
  'or-IN': ('Odia', 'ओड़िया'),
  'ta-IN': ('Tamil', 'तमिल'),
  'te-IN': ('Telugu', 'तेलुगु'),
  'kn-IN': ('Kannada', 'कन्नड़'),
  'ml-IN': ('Malayalam', 'मलयालम'),
  'en-IN': ('English', 'अंग्रेज़ी'),
};

/// The voice locale for the app's own language (en or hi)
String localeForAppLang(String appLang) => appLang == 'hi' ? hindiLocale : englishLocale;

/// The app language (en or hi) a voice locale keeps the screen in, or null for other languages
String? appLangFor(String locale) => locale == hindiLocale ? 'hi' : locale == englishLocale ? 'en' : null;

bool _isLatinLetter(int c) => (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) || (c >= 0xC0 && c <= 0x24F && c != 0xD7 && c != 0xF7);

/// Whether this code point is a letter (or vowel sign) of an Indian script: digits, the danda and
/// other punctuation in those blocks are left out.
bool _isIndicLetter(int c) {
  final low = c & 0x7F; // position inside the 128-wide block
  if (low >= 0x66 && low <= 0x6F) return false; // native digits (०-९, ০-৯, ...)
  if (c == 0x0964 || c == 0x0965) return false; // । ॥
  return true;
}

/// Letters counted per voice locale. Digits, spaces and punctuation are ignored.
Map<String, int> letterCounts(String text) {
  final counts = <String, int>{};
  for (final c in text.runes) {
    if (_isLatinLetter(c)) {
      counts[englishLocale] = (counts[englishLocale] ?? 0) + 1;
      continue;
    }
    for (final s in _scripts) {
      if (c >= s.from && c <= s.to) {
        if (_isIndicLetter(c)) counts[s.locale] = (counts[s.locale] ?? 0) + 1;
        break;
      }
    }
  }
  return counts;
}

/// The voice locale of the script with the most letters, or null when there are no letters
/// (only digits or punctuation). A tie goes to the Indian script, since Indian voices also read
/// English words but an English voice can't read Indian letters.
String? dominantLocale(String text) {
  final counts = letterCounts(text);
  String? best;
  var most = 0;
  for (final e in counts.entries) {
    if (e.value > most || (e.value == most && e.key != englishLocale)) {
      best = e.key;
      most = e.value;
    }
  }
  return best;
}

/// The Indian script with the most letters, or null when the text has no Indian letters.
String? _dominantIndian(String text) {
  final counts = letterCounts(text)..remove(englishLocale);
  if (counts.isEmpty) return null;
  return counts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
}

/// The voice for one sentence of a reply whose whole text is in [lineLocale]:
/// - a sentence with Indian letters gets the voice of its main Indian script, even with English
///   words in it ("आपका PIN क्या है?"), because an English voice can't read Indian letters;
/// - a sentence in English letters only keeps the reply's voice, so a name or a borrowed word
///   inside a Hindi reply doesn't switch voices midway (Indian voices read English words fine);
/// - a sentence with no letters at all (a number) keeps the reply's voice too.
String sentenceLocale(String sentence, String lineLocale) => _dominantIndian(sentence) ?? lineLocale;
