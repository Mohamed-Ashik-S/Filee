package app.filee.engine

/** Messages the engine refers to by key. Wording matches public/js/i18n.js where the key exists there. */
object Messages {
    private val EN = mapOf(
        "errEmpty" to "I did not get an answer. Please try again.",
        "errDate" to "I could not understand that date. Say it like “15 March 1950” or “15/03/1950”.",
        "errFuture" to "That date is in the future. Please say your birth date again.",
        "errPhone" to "A mobile number has 10 digits and starts with 6, 7, 8 or 9. Please say it again.",
        "errAadhaar" to "An Aadhaar number has 12 digits. Please say it again.",
        "errAadhaarCheck" to "That Aadhaar number does not look right. Please check the card and say it again.",
        "errPincode" to "A PIN code has 6 digits. Please say it again.",
        "errNumber" to "I could not find a number. Please say it again.",
        "errName" to "I could not understand that name. Please say it again.",
        "errChoice" to "Please choose one of the options shown.",
        "errEmail" to "I could not understand that email. Say it like “ramesh at gmail dot com”, or skip.",
        "errIfsc" to "An IFSC code has 11 characters: 4 letters, then 0, then 6 letters or digits. Say each one, like “S B I N zero zero zero one two three four”.",
        "errPan" to "A PAN has 10 characters: 5 letters, 4 digits, then 1 letter. Please say each one.",
        "confirmSpeak" to "I heard {digits}. Is that correct? Say yes or no.",
        "sayAgain" to "Okay. Please say it again.",
        "laterNoted" to "Noted. We will list it at the end.",
        "noHelp" to "I do not have more help for this one. You can say skip.",
        "reviewHeading" to "Check your answers",
        "reviewIntro" to "Please check your answers.",
        "reviewLead" to "Say “change address” or tap Change to fix an answer. Say “yes” when all are correct.",
        "reviewNoMatch" to "I did not understand. Say “change” and the field name, or “yes” if all is correct.",
        "reviewNeedAny" to "You have not answered any question yet.",
        "finished" to "Your form is ready.",
    )
    private val HI = mapOf(
        "errEmpty" to "मुझे जवाब नहीं मिला। कृपया फिर कोशिश करें।",
        "errDate" to "मैं वह तारीख़ समझ नहीं पाया। ऐसे बोलिए: “15 मार्च 1950” या “15/03/1950”।",
        "errFuture" to "यह तारीख़ भविष्य की है। कृपया जन्म तिथि फिर बताइए।",
        "errPhone" to "मोबाइल नंबर 10 अंकों का होता है और 6, 7, 8 या 9 से शुरू होता है। कृपया फिर बताइए।",
        "errAadhaar" to "आधार नंबर 12 अंकों का होता है। कृपया फिर बताइए।",
        "errAadhaarCheck" to "यह आधार नंबर सही नहीं लग रहा। कृपया कार्ड देखकर फिर बताइए।",
        "errPincode" to "पिन कोड 6 अंकों का होता है। कृपया फिर बताइए।",
        "errNumber" to "मुझे कोई संख्या नहीं मिली। कृपया फिर बताइए।",
        "errName" to "मैं वह नाम समझ नहीं पाया। कृपया फिर बताइए।",
        "errChoice" to "कृपया दिखाए गए विकल्पों में से एक चुनिए।",
        "errEmail" to "मैं वह ईमेल समझ नहीं पाया। ऐसे बोलिए: “ramesh at gmail dot com”, या छोड़ दीजिए।",
        "errIfsc" to "आईएफ़एससी कोड में 11 अक्षर होते हैं: पहले 4 अक्षर, फिर 0, फिर 6 अक्षर या अंक। हर एक अलग बोलिए, जैसे “S B I N zero zero zero one two three four”।",
        "errPan" to "पैन में 10 अक्षर होते हैं: 5 अक्षर, 4 अंक, फिर 1 अक्षर। कृपया हर एक अलग बोलिए।",
        "confirmSpeak" to "मैंने सुना {digits}। क्या यह सही है? हाँ या नहीं बोलिए।",
        "sayAgain" to "ठीक है। कृपया फिर बताइए।",
        "laterNoted" to "ठीक है। हम अंत में इसकी सूची देंगे।",
        "noHelp" to "इसके लिए मेरे पास और जानकारी नहीं है। आप छोड़ो बोल सकते हैं।",
        "reviewHeading" to "अपने जवाब जाँचिए",
        "reviewIntro" to "कृपया अपने जवाब जाँचिए।",
        "reviewLead" to "जवाब बदलने के लिए “पता बदलो” बोलिए या बदलें दबाइए। सब सही हो तो “हाँ” बोलिए।",
        "reviewNoMatch" to "मैं समझा नहीं। “बदलो” और खाने का नाम बोलिए, या सब सही हो तो “हाँ”।",
        "reviewNeedAny" to "आपने अभी तक कोई सवाल नहीं भरा।",
        "finished" to "आपका फ़ॉर्म तैयार है।",
    )

    val KEYS: Set<String> get() = EN.keys

    fun get(key: String, lang: Lang, vararg args: Pair<String, String>): String {
        var s = (if (lang == Lang.HI) HI[key] else null) ?: EN[key] ?: key
        for ((k, v) in args) s = s.replace("{$k}", v)
        return s
    }

    fun hasHindi(key: String) = key in HI
}
