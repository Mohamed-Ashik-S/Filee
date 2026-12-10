// Voice commands and "change address" lookups. Port of the command part of public/js/format.js.

import 'format.dart';
import 'skill.dart';

String _clean(String s) => toAsciiDigits(s)
    .toLowerCase()
    .replaceAll(RegExp(r'''[.,!?।"'’]'''), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

enum Command { repeat, skip, back, yes, help, later, no }

// Order matters: the first list that contains the phrase wins (same order as the web version).
const List<(Command, Set<String>)> _commands = [
  (Command.repeat, {'repeat', 'repeat that', 'repeat question', 'again', 'say again', 'say that again', 'once more', 'दोबारा', 'फिर से', 'फिर से बोलो', 'दोहराओ', 'दोहराइए', 'repeat karo', 'phir se', 'dobara'}),
  (Command.skip, {'skip', 'skip this', 'next', 'pass', 'छोड़ो', 'छोड़ दो', 'छोड़ें', 'आगे', 'अगला', 'chhodo', 'agla', 'aage'}),
  (Command.back, {'back', 'go back', 'previous', 'पीछे', 'वापस', 'पिछला', 'peeche', 'pichla', 'wapas'}),
  (Command.yes, {'yes', 'yeah', 'yep', 'correct', 'right', 'ok', 'okay', 'confirm', 'confirmed', 'done', 'submit', 'all correct', 'that is correct', 'thats correct', 'haan', 'han', 'ha', 'sahi', 'theek', 'theek hai', 'हाँ', 'हां', 'हा', 'जी हाँ', 'जी हां', 'सही', 'ठीक', 'ठीक है', 'सब सही', 'पक्का', 'कन्फर्म'}),
  (Command.help, {'help', 'help me', 'where', 'where is it', 'where do i find it', 'where do i find this', 'what is this', 'what is that', 'how', 'i need help', 'मदद', 'मदद करो', 'मदद चाहिए', 'कहाँ मिलेगा', 'कहां मिलेगा', 'यह क्या है', 'madad', 'kahan milega'}),
  (Command.later, {'i dont know', 'i do not know', 'dont know', 'no idea', 'not sure', 'i dont have it', 'i do not have it', 'i dont have this', 'dont have it', 'i dont remember', 'i forgot', 'later', 'पता नहीं', 'नहीं पता', 'मालूम नहीं', 'नहीं मालूम', 'मेरे पास नहीं है', 'याद नहीं', 'बाद में', 'pata nahi', 'maloom nahi', 'baad mein'}),
  (Command.no, {'no', 'nope', 'wrong', 'incorrect', 'not correct', 'nahi', 'nahin', 'galat', 'नहीं', 'नही', 'गलत', 'ग़लत', 'नहीं नहीं'}),
];

Command? parseCommand(String text) {
  final c = _clean(text);
  if (c.isEmpty) return null;
  for (final (cmd, list) in _commands) {
    if (list.contains(c)) return cmd;
  }
  return null;
}

const _stop = {'change', 'edit', 'correct', 'fix', 'redo', 'update', 'my', 'the', 'field', 'please', 'to', 'of',
  'badlo', 'badal', 'badlen', 'badlein', 'badalna', 'badalo', 'sudharo', 'karo', 'ka', 'ki', 'mera', 'meri', 'बदलो', 'बदलें', 'बदल', 'सुधारो', 'सुधारें', 'ठीक', 'करो', 'कीजिए', 'का', 'की', 'मेरा', 'मेरी'};

/// Hindi typed in Roman letters ("shaakha badlo") -> the Devanagari word used in the labels.
const _romanHi = {
  'shaakha': 'शाखा', 'ब्रांच': 'शाखा', 'branch': 'शाखा', 'shakha': 'शाखा', 'shaka': 'शाखा', 'saakha': 'शाखा',
  'naam': 'नाम', 'nam': 'नाम', 'khata': 'खाता', 'khaata': 'खाता', 'account': 'खाता',
  'rashi': 'राशि', 'raashi': 'राशि', 'paisa': 'राशि', 'paise': 'राशि',
  'hastakshar': 'हस्ताक्षर', 'sign': 'हस्ताक्षर', 'tareekh': 'तारीख', 'tarikh': 'तारीख', 'taareekh': 'तारीख',
  'pata': 'पता', 'umra': 'आयु', 'umar': 'आयु', 'age': 'आयु', 'aayu': 'आयु', 'ayu': 'आयु', 'janmatithi': 'जन्म',
  'mobile': 'मोबाइल', 'phone': 'फ़ोन',
};

/// "change address", "edit 3", "पता बदलो" -> index of the field in [fields], or -1.
int findFieldByText(List<SkillField> fields, String text) {
  final q = _clean(text);
  final m = RegExp(r'\b(\d{1,2})\b').firstMatch(q);
  if (m != null) {
    final i = int.parse(m[1]!) - 1;
    if (i >= 0 && i < fields.length) return i;
  }
  final words = q
      .split(' ')
      .where((w) => w.isNotEmpty && !_stop.contains(w) && !RegExp(r'^\d+$').hasMatch(w))
      .map((w) => _romanHi[w] ?? w)
      .toList();
  if (words.isEmpty) return -1;
  var best = -1;
  var bestScore = 0;
  for (var i = 0; i < fields.length; i++) {
    final f = fields[i];
    final label = _clean('${f.label.en} ${f.label.hi} ${f.id.replaceAll('_', ' ')}');
    final labelWords = label.split(' ');
    var score = 0;
    for (final w in words) {
      if (w.length < 2) continue;
      // A whole-word match counts double, so "खाता" picks "खाता क्रमांक" and not "खाताधारक का नाम"
      if (labelWords.contains(w)) {
        score += w.length * 2;
      } else if (label.contains(w)) {
        score += w.length;
      }
    }
    if (score > bestScore) {
      bestScore = score;
      best = i;
    }
  }
  return best;
}

/// Does the text look like it is asking to change something? (used in the review step)
bool isChangeRequest(String text) {
  final c = _clean(text);
  return RegExp(r'\b(change|edit|correct|fix|redo|update|badlo|badal|badlen|badlein|badalo|badalna|sudharo)\b').hasMatch(c) ||
      RegExp('(बदलो|बदलें|बदल|सुधारो|सुधारें|ठीक करो)').hasMatch(c);
}
