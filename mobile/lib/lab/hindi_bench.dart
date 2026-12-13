// Hindi writing (lab): English answers written in Hindi by Gemini Nano, each against the spellings a reader would
// accept and, for someone who does not read Hindi, turned back into English letters.

import 'package:filee_engine/filee_engine.dart';
import 'package:flutter/foundation.dart';

import '../agent/nano_hindi.dart';

const _cases = <(String, List<String>)>[
  ('Mohamed Ashik', ['मोहम्मद आशिक', 'मोहमद आशिक', 'मोहम्मद आशिक़']),
  ('Sunita Devi', ['सुनीता देवी']),
  ('Ravi Shankar Prasad', ['रवि शंकर प्रसाद', 'रविशंकर प्रसाद']),
  ('Lakshmi Narayanan', ['लक्ष्मी नारायणन', 'लक्ष्मी नारायणन्']),
  ('Gurpreet Singh', ['गुरप्रीत सिंह']),
  ('Abdul Rahman', ['अब्दुल रहमान', 'अब्दुल रहमान']),
  ('Chennai', ['चेन्नई']),
  ('Imphal', ['इंफाल', 'इम्फाल', 'इम्फ़ाल', 'इंफ़ाल']),
  ('Lucknow', ['लखनऊ']),
  ('Tiruchirappalli', ['तिरुचिरापल्ली', 'तिरुचिराप्पल्ली']),
  ('12 Gandhi Road, Chennai', ['12 गांधी रोड, चेन्नई', '12 गाँधी रोड, चेन्नई']),
  ('Indian', ['भारतीय']),
  ('Farmer', ['किसान', 'कृषक']),
  ('Teacher', ['शिक्षक', 'अध्यापक']),
  ('Near the old temple', ['पुराने मंदिर के पास', 'पुराने मंदिर के निकट']),
  ('State Bank of India', ['भारतीय स्टेट बैंक', 'स्टेट बैंक ऑफ़ इंडिया', 'स्टेट बैंक ऑफ इंडिया']),
];

Future<void> runHindiBench() async {
  var right = 0, usable = 0;
  for (final (english, accepted) in _cases) {
    String got;
    try {
      got = await NanoHindi.convert(english);
    } catch (e) {
      got = 'failed: $e';
    }
    final picked = pickHindi(english, got);
    final ok = picked != null && accepted.contains(picked);
    if (picked != null) usable++;
    if (ok) right++;
    debugPrint('FILEE_HINDI ${ok ? 'ok ' : '-- '} $english -> $got (${picked == null ? 'not used' : toLatin(picked)})');
  }
  debugPrint('FILEE_HINDI done: $right of ${_cases.length} as expected, $usable usable');
}
