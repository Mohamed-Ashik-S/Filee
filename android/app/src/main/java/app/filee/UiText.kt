package app.filee

import app.filee.engine.Lang

/** Words on buttons and headings, in English and Hindi. Messages spoken by the flow live in the engine (Messages). */
object UiText {
    private val all = mapOf(
        "tagline" to ("Fill any form by speaking. Works without internet." to "बोलकर कोई भी फ़ॉर्म भरिए। बिना इंटरनेट के चलता है।"),
        "whichForm" to ("Which form do you need?" to "आपको कौन सा फ़ॉर्म चाहिए?"),
        "find" to ("Find" to "खोजें"),
        "noMatch" to ("No form in the library matches. Pick one below." to "लाइब्रेरी में ऐसा फ़ॉर्म नहीं मिला। नीचे से चुनिए।"),
        "library" to ("Form library" to "फ़ॉर्म लाइब्रेरी"),
        "sample" to ("Sample layout" to "नमूना फ़ॉर्म"),
        "photo" to ("Read a new form from a photo" to "फ़ोटो से नया फ़ॉर्म पढ़ें"),
        "photoSoon" to ("Coming in a later version." to "अगले संस्करण में आएगा।"),
        "keepReady" to ("Keep these ready" to "ये तैयार रखिए"),
        "start" to ("Start" to "शुरू करें"),
        "typeAnswer" to ("Type your answer" to "अपना जवाब लिखिए"),
        "send" to ("Send" to "भेजें"),
        "speak" to ("Speak" to "बोलें"),
        "noVoice" to ("Voice input is not available on this phone. Please type." to "इस फ़ोन पर बोलकर जवाब देना उपलब्ध नहीं है। कृपया लिखिए।"),
        "repeat" to ("Repeat" to "दोबारा"),
        "skip" to ("Skip" to "छोड़ें"),
        "back" to ("Back" to "पीछे"),
        "help" to ("Where do I find it?" to "कहाँ मिलेगा?"),
        "dontKnow" to ("I don't know" to "पता नहीं"),
        "yes" to ("Yes" to "हाँ"),
        "no" to ("No" to "नहीं"),
        "change" to ("Change" to "बदलें"),
        "allCorrect" to ("All correct" to "सब सही है"),
        "notAnswered" to ("Not answered" to "जवाब नहीं दिया"),
        "yourForm" to ("Your filled form" to "आपका भरा हुआ फ़ॉर्म"),
        "answerList" to ("Copy these onto the paper form" to "इन्हें काग़ज़ के फ़ॉर्म पर लिखिए"),
        "byHand" to ("Do these by hand" to "ये हाथ से कीजिए"),
        "stillToFind" to ("Still to find" to "अभी ढूँढना है"),
        "newForm" to ("Fill another form" to "दूसरा फ़ॉर्म भरें"),
        "noPreview" to ("No picture of this sample form on the phone yet. Your answers are listed below." to "इस नमूना फ़ॉर्म की तस्वीर अभी फ़ोन पर नहीं है। आपके जवाब नीचे लिखे हैं।"),
        "question" to ("Question {n} of {total}" to "सवाल {n} / {total}"),
    )

    fun get(key: String, lang: Lang, vararg args: Pair<String, Any>): String {
        val pair = all[key] ?: return key
        var s = if (lang == Lang.HI) pair.second else pair.first
        for ((k, v) in args) s = s.replace("{$k}", v.toString())
        return s
    }
}
