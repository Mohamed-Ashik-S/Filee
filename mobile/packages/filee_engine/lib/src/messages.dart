import 'skill.dart';

/// Messages the engine and app refer to by key. Wording matches public/js/i18n.js where the key exists there.
class Messages {
  Messages._();

  static const Map<String, (String, String)> _all = {
    'errEmpty': ('I did not get an answer. Please try again.', 'मुझे जवाब नहीं मिला। कृपया फिर कोशिश करें।'),
    'errDate': ('I could not understand that date. Say it like “15 March 1950” or “15/03/1950”.', 'मैं वह तारीख़ समझ नहीं पाया। ऐसे बोलिए: “15 मार्च 1950” या “15/03/1950”।'),
    'errFuture': ('That date is in the future. Please say your birth date again.', 'यह तारीख़ भविष्य की है। कृपया जन्म तिथि फिर बताइए।'),
    'errPhone': ('A mobile number has 10 digits and starts with 6, 7, 8 or 9. Please say it again.', 'मोबाइल नंबर 10 अंकों का होता है और 6, 7, 8 या 9 से शुरू होता है। कृपया फिर बताइए।'),
    'errAadhaar': ('An Aadhaar number has 12 digits. Please say it again.', 'आधार नंबर 12 अंकों का होता है। कृपया फिर बताइए।'),
    'errAadhaarCheck': ('That Aadhaar number does not look right. Please check the card and say it again.', 'यह आधार नंबर सही नहीं लग रहा। कृपया कार्ड देखकर फिर बताइए।'),
    'errPincode': ('A PIN code has 6 digits. Please say it again.', 'पिन कोड 6 अंकों का होता है। कृपया फिर बताइए।'),
    'errNumber': ('I could not find a number. Please say it again.', 'मुझे कोई संख्या नहीं मिली। कृपया फिर बताइए।'),
    'errName': ('I could not understand that name. Please say it again.', 'मैं वह नाम समझ नहीं पाया। कृपया फिर बताइए।'),
    'errChoice': ('Please choose one of the options shown.', 'कृपया दिखाए गए विकल्पों में से एक चुनिए।'),
    'errEmail': ('I could not understand that email. Say it like “ramesh at gmail dot com”, or skip.', 'मैं वह ईमेल समझ नहीं पाया। ऐसे बोलिए: “ramesh at gmail dot com”, या छोड़ दीजिए।'),
    'errIfsc': ('An IFSC code has 11 characters: 4 letters, then 0, then 6 letters or digits. Say each one, like “S B I N zero zero zero one two three four”.', 'आईएफ़एससी कोड में 11 अक्षर होते हैं: पहले 4 अक्षर, फिर 0, फिर 6 अक्षर या अंक। हर एक अलग बोलिए, जैसे “S B I N zero zero zero one two three four”।'),
    'errPan': ('A PAN has 10 characters: 5 letters, 4 digits, then 1 letter. Please say each one.', 'पैन में 10 अक्षर होते हैं: 5 अक्षर, 4 अंक, फिर 1 अक्षर। कृपया हर एक अलग बोलिए।'),
    'confirmSpeak': ('I heard {digits}. Is that correct? Say yes or no.', 'मैंने सुना {digits}। क्या यह सही है? हाँ या नहीं बोलिए।'),
    'typeIt': ('Please type it in the box below.', 'कृपया इसे नीचे के बॉक्स में टाइप कीजिए।'),
    'sayAgain':('Okay. Please say it again.', 'ठीक है। कृपया फिर बताइए।'),
    'laterNoted': ('Noted. We will list it at the end.', 'ठीक है। हम अंत में इसकी सूची देंगे।'),
    'noHelp': ('I do not have more help for this one. You can say skip.', 'इसके लिए मेरे पास और जानकारी नहीं है। आप छोड़ो बोल सकते हैं।'),
    'reviewHeading': ('Check your answers', 'अपने जवाब जाँचिए'),
    'reviewIntro': ('Please check your answers.', 'कृपया अपने जवाब जाँचिए।'),
    'reviewLead': ('Say “change address” or tap Change to fix an answer. Say “yes” when all are correct.', 'जवाब बदलने के लिए “पता बदलो” बोलिए या बदलें दबाइए। सब सही हो तो “हाँ” बोलिए।'),
    'reviewNoMatch': ('I did not understand. Say “change” and the field name, or “yes” if all is correct.', 'मैं समझा नहीं। “बदलो” और खाने का नाम बोलिए, या सब सही हो तो “हाँ”।'),
    'reviewNeedAny': ('You have not answered any question yet.', 'आपने अभी तक कोई सवाल नहीं भरा।'),
    'finished': ('Your form is ready.', 'आपका फ़ॉर्म तैयार है।'),
  };

  static Iterable<String> get keys => _all.keys;

  static String get(String key, Lang lang, [Map<String, String> args = const {}]) {
    final pair = _all[key];
    var s = pair == null ? key : (lang == Lang.hi && pair.$2.isNotEmpty ? pair.$2 : pair.$1);
    args.forEach((k, v) => s = s.replaceAll('{$k}', v));
    return s;
  }

  static bool hasHindi(String key) => (_all[key]?.$2 ?? '').isNotEmpty;
}
