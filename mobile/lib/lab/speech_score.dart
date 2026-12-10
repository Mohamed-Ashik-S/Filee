/// Speech lab test set and scoring. Pure Dart, so it is unit tested.
///
/// Each sentence is something a user says while filling a form. It is scored two ways:
/// - keywords: every group must be found (any one spelling of it). This is what the form needs: the number, the
///   name, the place. A sentence passes when all its keywords are found.
/// - word error rate against the reference text (the lowest over its spellings, e.g. Latin and Devanagari).
library;

class SpeechSentence {
  final String id;
  final String lang; // en, hinglish
  final String text; // what the user reads aloud
  final List<String> refs; // accepted transcripts (the first is [text])
  final List<List<String>> keywords;
  const SpeechSentence(this.id, this.lang, this.text, this.keywords, {this.refs = const []});

  List<String> get allRefs => [text, ...refs];
}

const speechSentences = <SpeechSentence>[
  // English, Indian names, places and numbers
  SpeechSentence('en-name', 'en', 'My name is Mohamed Ashik', [
    ['mohamed', 'mohammed', 'muhammad', 'mohammad'],
    ['ashik', 'ashiq', 'aashiq']
  ]),
  SpeechSentence('en-withdraw', 'en', 'I want to withdraw 25000 rupees', [
    ['25000', 'twenty five thousand'],
    ['withdraw']
  ], refs: ['I want to withdraw twenty five thousand rupees']),
  SpeechSentence('en-branch', 'en', 'My branch is Mangam', [
    ['mangam']
  ]),
  SpeechSentence('en-place', 'en', 'I live in Tiruchirappalli', [
    ['tiruchirappalli', 'tiruchirapalli', 'trichy']
  ]),
  SpeechSentence('en-phone', 'en', 'My phone number is 98401 23456', [
    ['9840123456']
  ]),
  SpeechSentence('en-dob', 'en', 'My date of birth is 14 March 1958', [
    ['14', 'fourteen'],
    ['march'],
    ['1958']
  ]),
  SpeechSentence('en-ifsc', 'en', 'The IFSC code is SBIN0001234', [
    ['sbin0001234', 'sbin 0001234']
  ], refs: ['The IFSC code is S B I N 0 0 0 1 2 3 4']),
  SpeechSentence('en-change', 'en', 'Change the amount to 5000', [
    ['5000', 'five thousand'],
    ['amount']
  ]),
  SpeechSentence('en-father', 'en', "My father's name is Ramasamy", [
    ['ramasamy', 'ramaswamy', 'ramasami']
  ]),
  SpeechSentence('en-yes', 'en', 'Yes, that is correct', [
    ['yes'],
    ['correct']
  ]),
  // Hinglish, said the way it is written here (Latin script); a Devanagari transcript counts too
  SpeechSentence('hinglish-sunita', 'hinglish', 'Mera naam Sunita Devi hai', [
    ['sunita', 'सुनीता'],
    ['devi', 'देवी']
  ], refs: ['मेरा नाम सुनीता देवी है']),
  SpeechSentence('hinglish-25000', 'hinglish', 'Mujhe pachchees hazaar rupaye nikalne hain', [
    ['25000', 'पच्चीस हजार', 'pachchees hazaar', 'pachees hazar', 'twenty five thousand'],
  ], refs: ['मुझे पच्चीस हजार रुपये निकालने हैं', 'मुझे 25000 रुपये निकालने हैं', 'mujhe 25000 rupaye nikalne hain']),
  SpeechSentence('hinglish-age', 'hinglish', 'Meri umar bahattar saal hai', [
    ['72', 'बहत्तर', 'bahattar', 'seventy two'],
  ], refs: ['मेरी उम्र बहत्तर साल है', 'मेरी उम्र 72 साल है', 'meri umar 72 saal hai']),
  SpeechSentence('hinglish-imphal', 'hinglish', 'Mera gaon Imphal ke paas hai', [
    ['imphal', 'इम्फाल', 'इंफाल']
  ], refs: ['मेरा गांव इम्फाल के पास है']),
  SpeechSentence('hinglish-husband', 'hinglish', 'Mere pati ka naam Rameshwar Prasad tha', [
    ['rameshwar', 'रामेश्वर'],
    ['prasad', 'प्रसाद']
  ], refs: ['मेरे पति का नाम रामेश्वर प्रसाद था']),
  SpeechSentence('hinglish-yes', 'hinglish', 'Haan, sab sahi hai', [
    ['haan', 'han', 'हां', 'yes'],
    ['sahi', 'सही']
  ], refs: ['हां सब सही है']),
  // Hinglish: Hindi words, often said in an English setting
  SpeechSentence('hinglish-name', 'hinglish', 'Mera naam Rajesh Kumar hai', [
    ['rajesh', 'राजेश'],
    ['kumar', 'कुमार']
  ], refs: ['मेरा नाम राजेश कुमार है']),
  SpeechSentence('hinglish-withdraw', 'hinglish', 'Mujhe 5000 rupaye nikalne hain', [
    ['5000', 'पांच हजार', 'five thousand', 'paanch hazaar', 'panch hazar'],
  ], refs: ['मुझे 5000 रुपये निकालने हैं', 'मुझे पांच हजार रुपये निकालने हैं']),
  SpeechSentence('hinglish-change', 'hinglish', 'Amount change karo, 3000 kar do', [
    ['3000', 'तीन हजार', 'three thousand', 'teen hazaar', 'teen hazar']
  ], refs: ['अमाउंट चेंज करो 3000 कर दो']),
  SpeechSentence('hinglish-account', 'hinglish', 'Mera account number 1234 5678 9012 hai', [
    ['123456789012']
  ], refs: ['मेरा अकाउंट नंबर 1234 5678 9012 है']),
];

final _punct = RegExp(r'[^\p{L}\p{M}\p{N}\s]', unicode: true);
final _digitGap = RegExp(r'(\d)[\s,.-]+(?=\d)');
final _spaces = RegExp(r'\s+');

/// Lower case, Devanagari digits to 0-9, nukta and chandrabindu folded, punctuation dropped, and digit groups
/// joined ("98401 23456" and "25,000" become one number).
String normalizeSpeech(String s) {
  final b = StringBuffer();
  for (final r in s.toLowerCase().runes) {
    if (r >= 0x0966 && r <= 0x096F) {
      b.writeCharCode(0x30 + r - 0x0966);
    } else if (r == 0x093C) {
      // nukta: ज़ -> ज
    } else if (r == 0x0901) {
      b.writeCharCode(0x0902); // ँ -> ं
    } else {
      b.writeCharCode(r);
    }
  }
  var t = b.toString().replaceAll(_punct, ' ');
  while (_digitGap.hasMatch(t)) {
    t = t.replaceAllMapped(_digitGap, (m) => m[1]!);
  }
  return t.replaceAll(_spaces, ' ').trim();
}

List<String> _words(String s) => normalizeSpeech(s).split(' ').where((w) => w.isNotEmpty).toList();

/// Word error rate: word edits (insert, delete, swap) over the number of reference words.
double wordErrorRate(String reference, String heard) {
  final r = _words(reference), h = _words(heard);
  if (r.isEmpty) return h.isEmpty ? 0 : 1;
  var prev = List<int>.generate(h.length + 1, (j) => j);
  for (var i = 1; i <= r.length; i++) {
    final cur = List<int>.filled(h.length + 1, 0)..[0] = i;
    for (var j = 1; j <= h.length; j++) {
      final cost = r[i - 1] == h[j - 1] ? 0 : 1;
      cur[j] = [prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost].reduce((a, b) => a < b ? a : b);
    }
    prev = cur;
  }
  return prev[h.length] / r.length;
}

class SpeechScore {
  final double wer;
  final List<String> missing; // keyword groups not found (their first spelling)
  const SpeechScore(this.wer, this.missing);
  bool get pass => missing.isEmpty;
}

SpeechScore scoreSpeech(SpeechSentence s, String heard) {
  final wer = s.allRefs.map((r) => wordErrorRate(r, heard)).reduce((a, b) => a < b ? a : b);
  final flat = normalizeSpeech(heard).replaceAll(' ', '');
  final missing = [
    for (final g in s.keywords)
      if (!g.any((k) => flat.contains(normalizeSpeech(k).replaceAll(' ', '')))) g.first
  ];
  return SpeechScore(wer, missing);
}
