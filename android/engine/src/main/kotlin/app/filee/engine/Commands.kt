package app.filee.engine

// Voice commands and "change address" lookups. Port of the command part of public/js/format.js.

private fun clean(s: String) = toAsciiDigits(s).lowercase().replace(Regex("[.,!?।\"'’]"), "").replace(Regex("\\s+"), " ").trim()

enum class Command { REPEAT, SKIP, BACK, YES, HELP, LATER, NO }

// Order matters: the first list that contains the phrase wins (same order as the web version).
private val COMMANDS: List<Pair<Command, Set<String>>> = listOf(
    Command.REPEAT to setOf("repeat", "repeat that", "repeat question", "again", "say again", "say that again", "once more", "दोबारा", "फिर से", "फिर से बोलो", "दोहराओ", "दोहराइए", "repeat karo", "phir se", "dobara"),
    Command.SKIP to setOf("skip", "skip this", "next", "pass", "छोड़ो", "छोड़ दो", "छोड़ें", "आगे", "अगला", "chhodo", "agla", "aage"),
    Command.BACK to setOf("back", "go back", "previous", "पीछे", "वापस", "पिछला", "peeche", "pichla", "wapas"),
    Command.YES to setOf("yes", "yeah", "yep", "correct", "right", "ok", "okay", "confirm", "confirmed", "done", "submit", "all correct", "that is correct", "thats correct", "haan", "han", "ha", "sahi", "theek", "theek hai", "हाँ", "हां", "हा", "जी हाँ", "जी हां", "सही", "ठीक", "ठीक है", "सब सही", "पक्का", "कन्फर्म"),
    Command.HELP to setOf("help", "help me", "where", "where is it", "where do i find it", "where do i find this", "what is this", "what is that", "how", "i need help", "मदद", "मदद करो", "मदद चाहिए", "कहाँ मिलेगा", "कहां मिलेगा", "यह क्या है", "madad", "kahan milega"),
    Command.LATER to setOf("i dont know", "i do not know", "dont know", "no idea", "not sure", "i dont have it", "i do not have it", "i dont have this", "dont have it", "i dont remember", "i forgot", "later", "पता नहीं", "नहीं पता", "मालूम नहीं", "नहीं मालूम", "मेरे पास नहीं है", "याद नहीं", "बाद में", "pata nahi", "maloom nahi", "baad mein"),
    Command.NO to setOf("no", "nope", "wrong", "incorrect", "not correct", "nahi", "nahin", "galat", "नहीं", "नही", "गलत", "ग़लत", "नहीं नहीं"),
)

fun parseCommand(text: String): Command? {
    val c = clean(text)
    if (c.isEmpty()) return null
    return COMMANDS.firstOrNull { (_, list) -> c in list }?.first
}

private val STOP = setOf("change", "edit", "correct", "fix", "redo", "update", "my", "the", "field", "please", "to", "of",
    "badlo", "badal", "badlen", "badlein", "badalna", "badalo", "sudharo", "karo", "ka", "ki", "mera", "meri", "बदलो", "बदलें", "बदल", "सुधारो", "सुधारें", "ठीक", "करो", "कीजिए", "का", "की", "मेरा", "मेरी")

/** Hindi typed in Roman letters ("shaakha badlo") -> the Devanagari word used in the labels. */
private val ROMAN_HI = mapOf(
    "shaakha" to "शाखा", "ब्रांच" to "शाखा", "branch" to "शाखा", "shakha" to "शाखा", "shaka" to "शाखा", "saakha" to "शाखा",
    "naam" to "नाम", "nam" to "नाम", "khata" to "खाता", "khaata" to "खाता", "account" to "खाता",
    "rashi" to "राशि", "raashi" to "राशि", "paisa" to "राशि", "paise" to "राशि",
    "hastakshar" to "हस्ताक्षर", "sign" to "हस्ताक्षर", "tareekh" to "तारीख", "tarikh" to "तारीख", "taareekh" to "तारीख",
    "pata" to "पता", "umra" to "आयु", "umar" to "आयु", "age" to "आयु", "aayu" to "आयु", "ayu" to "आयु", "janmatithi" to "जन्म", "mobile" to "मोबाइल", "phone" to "फ़ोन",
)

/** "change address", "edit 3", "पता बदलो" -> index of the field in [fields], or -1. */
fun findFieldByText(fields: List<Field>, text: String): Int {
    val q = clean(text)
    Regex("\\b(\\d{1,2})\\b").find(q)?.let { m ->
        val i = m.groupValues[1].toInt() - 1
        if (i in fields.indices) return i
    }
    val words = q.split(' ').filter { it.isNotEmpty() && it !in STOP && !it.all(Char::isDigit) }.map { ROMAN_HI[it] ?: it }
    if (words.isEmpty()) return -1
    var best = -1
    var bestScore = 0
    fields.forEachIndexed { i, f ->
        val label = clean("${f.label.en} ${f.label.hi} ${f.id.replace('_', ' ')}")
        val labelWords = label.split(' ')
        var score = 0
        for (w in words) {
            if (w.length < 2) continue
            // A whole-word match counts double, so "खाता" picks "खाता क्रमांक" and not "खाताधारक का नाम"
            if (w in labelWords) score += w.length * 2 else if (label.contains(w)) score += w.length
        }
        if (score > bestScore) { bestScore = score; best = i }
    }
    return best
}

/** Does the text look like it is asking to change something? (used in the review step) */
fun isChangeRequest(text: String): Boolean {
    val c = clean(text)
    return Regex("\\b(change|edit|correct|fix|redo|update|badlo|badal|badlen|badlein|badalo|badalna|sudharo)\\b").containsMatchIn(c) ||
        Regex("(बदलो|बदलें|बदल|सुधारो|सुधारें|ठीक करो)").containsMatchIn(c)
}
