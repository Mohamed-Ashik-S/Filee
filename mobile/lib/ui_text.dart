import 'package:filee_engine/filee_engine.dart';

/// Words on buttons and headings, in English and Hindi. Messages spoken by the flow live in the engine (Messages).
class UiText {
  UiText._();

  static const Map<String, (String, String)> _all = {
    'tagline': ('Fill any form by speaking. Works without internet.', 'बोलकर कोई भी फ़ॉर्म भरिए। बिना इंटरनेट के चलता है।'),
    'whichForm': ('Which form do you need?', 'आपको कौन सा फ़ॉर्म चाहिए?'),
    'find': ('Find', 'खोजें'),
    'noMatch': ('No form in the library matches. Pick one below.', 'लाइब्रेरी में ऐसा फ़ॉर्म नहीं मिला। नीचे से चुनिए।'),
    'library': ('Form library', 'फ़ॉर्म लाइब्रेरी'),
    'sample': ('Sample layout', 'नमूना फ़ॉर्म'),
    'photo': ('Read a new form from a photo', 'फ़ोटो से नया फ़ॉर्म पढ़ें'),
    'photoSoon': ('Coming in a later version.', 'अगले संस्करण में आएगा।'),
    'keepReady': ('Keep these ready', 'ये तैयार रखिए'),
    'typeAnswer': ('Type your answer', 'अपना जवाब लिखिए'),
    'send': ('Send', 'भेजें'),
    'speak': ('Speak', 'बोलें'),
    'listening': ('Listening…', 'सुन रहे हैं…'),
    'noVoice': ('Voice input is not available on this phone. Please type.', 'इस फ़ोन पर बोलकर जवाब देना उपलब्ध नहीं है। कृपया लिखिए।'),
    'repeat': ('Repeat', 'दोबारा'),
    'skip': ('Skip', 'छोड़ें'),
    'back': ('Back', 'पीछे'),
    'help': ('Where do I find it?', 'कहाँ मिलेगा?'),
    'dontKnow': ("I don't know", 'पता नहीं'),
    'yes': ('Yes', 'हाँ'),
    'no': ('No', 'नहीं'),
    'change': ('Change', 'बदलें'),
    'allCorrect': ('All correct', 'सब सही है'),
    'notAnswered': ('Not answered', 'जवाब नहीं दिया'),
    'answerList': ('Copy these onto the paper form', 'इन्हें काग़ज़ के फ़ॉर्म पर लिखिए'),
    'byHand': ('Do these by hand', 'ये हाथ से कीजिए'),
    'stillToFind': ('Still to find', 'अभी ढूँढना है'),
    'savePdf': ('Save or share as PDF', 'PDF सहेजें या भेजें'),
    'makingPdf': ('Making the PDF…', 'PDF बन रहा है…'),
    'pdfFailed': ('Could not make the PDF.', 'PDF नहीं बन सका।'),
    'filledOn': ('Filled on {date}', '{date} को भरा गया'),
    'pdfFooter': ('Filled with Filee on this phone. Check every answer before you sign.',
        'Filee से इस फ़ोन पर भरा गया। हस्ताक्षर से पहले हर जवाब जाँच लें।'),
    'newForm': ('Fill another form', 'दूसरा फ़ॉर्म भरें'),
    'noPreview': ('No picture of this sample form on the phone yet. Your answers are listed below.', 'इस नमूना फ़ॉर्म की तस्वीर अभी फ़ोन पर नहीं है। आपके जवाब नीचे लिखे हैं।'),
    'question': ('Question {n} of {total}', 'सवाल {n} / {total}'),
    'otherLang': ('हिंदी', 'English'),
  };

  static String get(String key, Lang lang, [Map<String, Object> args = const {}]) {
    final pair = _all[key];
    var s = pair == null ? key : (lang == Lang.hi ? pair.$2 : pair.$1);
    args.forEach((k, v) => s = s.replaceAll('{$k}', '$v'));
    return s;
  }
}
