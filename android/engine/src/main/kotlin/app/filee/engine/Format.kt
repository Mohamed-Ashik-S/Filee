package app.filee.engine

import java.time.LocalDate

// Answer formatting and validation. Kotlin port of public/js/format.js, plus the checks the offline plan adds
// (Aadhaar checksum, PAN, masking of spoken numbers). Pure functions, no Android, no AI.

private const val DEV_DIGITS = "०१२३४५६७८९"

fun toAsciiDigits(s: String): String = buildString(s.length) {
    for (c in s) { val i = DEV_DIGITS.indexOf(c); append(if (i >= 0) ('0' + i) else c) }
}

/** Spoken digits: English, Hindi in Devanagari, Hindi in Roman letters. */
internal val WORD_DIGITS: Map<String, Int> = mapOf(
    "zero" to 0, "oh" to 0, "one" to 1, "two" to 2, "three" to 3, "four" to 4, "five" to 5, "six" to 6, "seven" to 7, "eight" to 8, "nine" to 9,
    "shunya" to 0, "ek" to 1, "do" to 2, "teen" to 3, "char" to 4, "chaar" to 4, "paanch" to 5, "panch" to 5, "chhe" to 6, "che" to 6, "chhah" to 6, "saat" to 7, "aath" to 8, "nau" to 9,
    "शून्य" to 0, "ज़ीरो" to 0, "जीरो" to 0, "एक" to 1, "दो" to 2, "तीन" to 3, "चार" to 4, "पांच" to 5, "पाँच" to 5,
    "छह" to 6, "छः" to 6, "छे" to 6, "छ" to 6, "सात" to 7, "आठ" to 8, "नौ" to 9,
)

private val MULTIPLIERS: Map<String, Long> = mapOf(
    "thousand" to 1_000L, "hazaar" to 1_000L, "hazar" to 1_000L, "हज़ार" to 1_000L, "हजार" to 1_000L,
    "lakh" to 100_000L, "lakhs" to 100_000L, "lac" to 100_000L, "लाख" to 100_000L,
    "crore" to 10_000_000L, "करोड़" to 10_000_000L, "करोड" to 10_000_000L,
)

private val TOKEN_SPLIT = Regex("[\\s,.\\-/:;]+")
private fun tokens(text: String) = toAsciiDigits(text).lowercase().split(TOKEN_SPLIT).filter { it.isNotEmpty() }
private val ALL_DIGITS = Regex("^\\d+$")
private val ONE_DIGIT = Regex("^\\d$")

/** "9 8 7 6", "double 5", "९८७६" -> "9876" */
fun digitsFrom(text: String): String {
    val t = tokens(text)
    val out = StringBuilder()
    var i = 0
    while (i < t.size) {
        val w = t[i]
        when {
            ALL_DIGITS.matches(w) -> out.append(w)
            w == "double" || w == "triple" || w == "डबल" || w == "ट्रिपल" -> {
                val times = if (w == "triple" || w == "ट्रिपल") 3 else 2
                val next = t.getOrNull(i + 1)
                val d = when {
                    next == null -> null
                    ONE_DIGIT.matches(next) -> next
                    next in WORD_DIGITS -> WORD_DIGITS.getValue(next).toString()
                    else -> null
                }
                if (d != null) { out.append(d.repeat(times)); i++ }
            }
            w in WORD_DIGITS -> out.append(WORD_DIGITS.getValue(w))
        }
        i++
    }
    return out.toString()
}

/** "9876" -> "9, 8, 7, 6" so a voice reads it digit by digit. */
fun speakableDigits(value: String): String = value.toList().joinToString(", ")

private val MONTHS: Map<String, Int> = mapOf(
    "jan" to 1, "january" to 1, "feb" to 2, "february" to 2, "mar" to 3, "march" to 3, "apr" to 4, "april" to 4, "may" to 5, "jun" to 6, "june" to 6,
    "jul" to 7, "july" to 7, "aug" to 8, "august" to 8, "sep" to 9, "sept" to 9, "september" to 9, "oct" to 10, "october" to 10,
    "nov" to 11, "november" to 11, "dec" to 12, "december" to 12,
    "जनवरी" to 1, "फरवरी" to 2, "फ़रवरी" to 2, "मार्च" to 3, "अप्रैल" to 4, "मई" to 5, "जून" to 6, "जुलाई" to 7, "अगस्त" to 8,
    "सितंबर" to 9, "सितम्बर" to 9, "अक्टूबर" to 10, "अक्तूबर" to 10, "नवंबर" to 11, "नवम्बर" to 11, "दिसंबर" to 12, "दिसम्बर" to 12,
)

private fun pad2(n: Int) = n.toString().padStart(2, '0')

private fun validDate(d: Int?, m: Int?, y: Int?): Boolean {
    if (d == null || m == null || y == null) return false
    if (y !in 1900..2100 || m !in 1..12 || d < 1) return false
    return runCatching { LocalDate.of(y, m, d) }.isSuccess
}

private fun fullYear(y: Int, now: LocalDate): Int = when {
    y >= 100 -> y
    y <= now.year % 100 -> 2000 + y
    else -> 1900 + y
}

/** Returns "DD/MM/YYYY" or null. */
fun parseDate(text: String, now: LocalDate = LocalDate.now()): String? {
    val t = toAsciiDigits(text).lowercase().replace(Regex("(\\d+)(st|nd|rd|th)\\b"), "$1").replace(",", " ")
    val ws = t.split(Regex("[\\s/.\\-]+")).filter { it.isNotEmpty() }
    val monthWord = ws.firstOrNull { it in MONTHS }
    val nums = Regex("\\d+").findAll(t).map { it.value }.toList()

    var d: Int? = null
    var m: Int? = null
    var y: Int? = null
    if (monthWord != null) {
        m = MONTHS.getValue(monthWord)
        val ints = nums.map { it.toInt() }
        val yearIdx = nums.indexOfFirst { it.length == 4 }
        if (yearIdx >= 0) {
            y = ints[yearIdx]
            d = ints.filterIndexed { i, _ -> i != yearIdx }.firstOrNull()
        } else if (ints.size >= 2) {
            d = ints[0]
            y = fullYear(ints[1], now)
        }
    } else if (nums.size >= 3) {
        d = nums[0].toIntOrNull(); m = nums[1].toIntOrNull()
        y = nums[2].toIntOrNull()?.let { fullYear(it, now) }
    } else if (nums.size == 1 && nums[0].length == 8) {
        d = nums[0].substring(0, 2).toInt(); m = nums[0].substring(2, 4).toInt(); y = nums[0].substring(4).toInt()
    } else {
        // spoken digits like "one five zero three one nine five zero"
        val ds = digitsFrom(text)
        if (ds.length == 8) { d = ds.substring(0, 2).toInt(); m = ds.substring(2, 4).toInt(); y = ds.substring(4).toInt() }
    }
    if (!validDate(d, m, y)) return null
    return "${pad2(d!!)}/${pad2(m!!)}/$y"
}

private fun parseAmount(text: String): String {
    var mult = 1L
    for (w in tokens(text)) MULTIPLIERS[w]?.let { mult = it }
    val digits = digitsFrom(text.replace(Regex("(\\d),(?=\\d{2,3}\\b)"), "$1"))
    if (digits.isEmpty()) return ""
    if (mult > 1) return digits.toBigInteger().multiply(mult.toBigInteger()).toString()
    return digits
}

private fun parsePhone(text: String): String {
    val d = digitsFrom(text)
    return when {
        d.length == 12 && d.startsWith("91") -> d.substring(2)
        d.length == 11 && d.startsWith("0") -> d.substring(1)
        else -> d
    }
}

private fun matchOption(field: Field, text: String): Option? {
    val q = text.trim().lowercase()
    if (q.isEmpty()) return null
    val opts = field.options
    val qa = toAsciiDigits(q)
    if (ONE_DIGIT.matches(qa)) opts.getOrNull(qa.toInt() - 1)?.let { return it }
    // Exact match beats "answer contains option" beats "option contains answer"
    var best: Option? = null
    var bestScore = 0
    for (o in opts) {
        for (n in (listOf(o.en, o.hi) + o.aliases).map { it.lowercase() }.filter { it.isNotEmpty() }) {
            val score = when {
                q == n -> 1000
                n.length > 2 && q.contains(n) -> 100 + n.length
                q.length > 2 && n.contains(q) -> q.length
                else -> 0
            }
            if (score > bestScore) { best = o; bestScore = score }
        }
    }
    return best
}

/** "S B I N zero zero one two" -> "SBIN0012" (letters and spoken digits, spaces removed). */
fun spellOut(text: String): String = tokens(text).joinToString("") { w ->
    WORD_DIGITS[w]?.toString() ?: w.replace(Regex("[^a-z0-9]"), "")
}.uppercase()

/** "ramesh at gmail dot com" -> "ramesh@gmail.com" */
fun parseEmail(text: String): String {
    var s = toAsciiDigits(text).lowercase().trim()
    if (!s.contains('@')) s = s.replace(Regex("\\s+(?:at the rate(?: of)?|at|एट द रेट|एट)\\s+"), "@")
    return s.replace(Regex("\\s+(?:dot|डॉट|डाट)\\s+"), ".").replace(Regex("\\s+"), "").replace(Regex("[.,]+$"), "")
}

// ---- Identity number checks (offline plan section 5.7) ----

private val VERHOEFF_D = arrayOf(
    intArrayOf(0, 1, 2, 3, 4, 5, 6, 7, 8, 9), intArrayOf(1, 2, 3, 4, 0, 6, 7, 8, 9, 5),
    intArrayOf(2, 3, 4, 0, 1, 7, 8, 9, 5, 6), intArrayOf(3, 4, 0, 1, 2, 8, 9, 5, 6, 7),
    intArrayOf(4, 0, 1, 2, 3, 9, 5, 6, 7, 8), intArrayOf(5, 9, 8, 7, 6, 0, 4, 3, 2, 1),
    intArrayOf(6, 5, 9, 8, 7, 1, 0, 4, 3, 2), intArrayOf(7, 6, 5, 9, 8, 2, 1, 0, 4, 3),
    intArrayOf(8, 7, 6, 5, 9, 3, 2, 1, 0, 4), intArrayOf(9, 8, 7, 6, 5, 4, 3, 2, 1, 0),
)
private val VERHOEFF_P = arrayOf(
    intArrayOf(0, 1, 2, 3, 4, 5, 6, 7, 8, 9), intArrayOf(1, 5, 7, 6, 2, 8, 3, 0, 9, 4),
    intArrayOf(5, 8, 0, 3, 7, 9, 6, 1, 4, 2), intArrayOf(8, 9, 1, 6, 0, 4, 3, 5, 2, 7),
    intArrayOf(9, 4, 5, 3, 1, 2, 6, 8, 7, 0), intArrayOf(4, 2, 8, 6, 5, 7, 3, 9, 0, 1),
    intArrayOf(2, 7, 9, 3, 8, 0, 6, 4, 1, 5), intArrayOf(7, 0, 4, 6, 9, 1, 3, 2, 5, 8),
)
private val VERHOEFF_INV = intArrayOf(0, 4, 3, 2, 1, 5, 6, 7, 8, 9)

/** True if the last digit is a correct Verhoeff check digit (Aadhaar uses this). */
fun verhoeffValid(digits: String): Boolean {
    if (digits.isEmpty() || !ALL_DIGITS.matches(digits)) return false
    var c = 0
    digits.reversed().forEachIndexed { i, ch -> c = VERHOEFF_D[c][VERHOEFF_P[i % 8][ch - '0']] }
    return c == 0
}

/** The Verhoeff check digit to append to [digits]. */
fun verhoeffCheckDigit(digits: String): Int {
    var c = 0
    digits.reversed().forEachIndexed { i, ch -> c = VERHOEFF_D[c][VERHOEFF_P[(i + 1) % 8][ch - '0']] }
    return VERHOEFF_INV[c]
}

/** 12 digits, does not start with 0 or 1, correct check digit. */
fun aadhaarValid(digits: String): Boolean =
    Regex("^[2-9]\\d{11}$").matches(digits) && verhoeffValid(digits)

/** PAN: 5 letters (4th = holder type), 4 digits, 1 letter. */
fun panValid(pan: String): Boolean = Regex("^[A-Z]{3}[ABCFGHJLPT][A-Z]\\d{4}[A-Z]$").matches(pan)

// ---- Masking (principle 2: numbers never enter any AI model) ----

private const val MASK = "[number]"

/** Letters, digits and combining marks (the vowel signs in "दो", "पाँच") belong to a word; anything else is punctuation. */
private fun Char.isWordChar(): Boolean = isLetterOrDigit() ||
    Character.getType(this).let { it == Character.NON_SPACING_MARK.toInt() || it == Character.COMBINING_SPACING_MARK.toInt() }

/**
 * Replaces any run of four or more digits in [text], written or spoken ("nine eight seven six", "double five ...",
 * "९८७६"), with "[number]". Run on every piece of speech before it may reach a language model.
 */
fun maskNumbers(text: String): String {
    val parts = text.split(Regex("(?<=\\s)|(?=\\s)")) // keep the spaces as their own parts
    val out = StringBuilder()
    var run = mutableListOf<String>()
    var runDigits = 0

    fun flush() {
        if (run.isEmpty()) return
        // trailing spaces in a run are kept, not masked
        val trailing = run.takeLastWhile { it.isBlank() }
        val body = run.dropLast(trailing.size)
        if (runDigits >= 4) {
            // keep punctuation around the number: "(98765 43210)." -> "([number])."
            out.append(body.first().takeWhile { !it.isWordChar() }).append(MASK).append(body.last().takeLastWhile { !it.isWordChar() })
        } else body.forEach { out.append(it) }
        trailing.forEach { out.append(it) }
        run = mutableListOf(); runDigits = 0
    }

    for (p in parts) {
        if (p.isBlank()) { if (run.isNotEmpty()) run.add(p) else out.append(p); continue }
        val w = toAsciiDigits(p).lowercase().trim { !it.isWordChar() }
        val digitCount = when {
            w.isNotEmpty() && Regex("^[\\d\\-./,]+$").matches(w) && w.any { it.isDigit() } -> w.count { it.isDigit() }
            w in WORD_DIGITS -> 1
            w == "double" || w == "triple" || w == "डबल" || w == "ट्रिपल" -> 1
            else -> -1
        }
        if (digitCount < 0) { flush(); out.append(p) } else { run.add(p); runDigits += digitCount }
    }
    flush()
    return out.toString()
}

// ---- Validation ----

/** Types whose value is read back character by character and confirmed with yes / no. */
val CONFIRM_TYPES = setOf("phone", "aadhaar", "pincode", "number", "ifsc", "pan")

sealed interface Checked {
    data class Ok(val value: String) : Checked
    /** [error] is a message key, see Messages. */
    data class Bad(val error: String) : Checked
}

/** Validate and format one answer. */
fun validateAnswer(field: Field, raw: String?, now: LocalDate = LocalDate.now()): Checked {
    val text = raw.orEmpty().trim()
    if (text.isEmpty()) return Checked.Bad("errEmpty")
    return when (field.type) {
        "date" -> {
            val v = parseDate(text, now) ?: return Checked.Bad("errDate")
            if (Regex("dob|birth", RegexOption.IGNORE_CASE).containsMatchIn(field.id)) {
                val (d, m, y) = v.split('/').map { it.toInt() }
                if (LocalDate.of(y, m, d).isAfter(now)) return Checked.Bad("errFuture")
            }
            Checked.Ok(v)
        }
        "phone" -> parsePhone(text).let { if (Regex("^[6-9]\\d{9}$").matches(it)) Checked.Ok(it) else Checked.Bad("errPhone") }
        "aadhaar" -> {
            val v = digitsFrom(text)
            when {
                !Regex("^\\d{12}$").matches(v) -> Checked.Bad("errAadhaar")
                !aadhaarValid(v) -> Checked.Bad("errAadhaarCheck")
                else -> Checked.Ok(v)
            }
        }
        "pincode" -> digitsFrom(text).let { if (Regex("^[1-9]\\d{5}$").matches(it)) Checked.Ok(it) else Checked.Bad("errPincode") }
        "email" -> parseEmail(text).let { if (Regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]{2,}$").matches(it)) Checked.Ok(it) else Checked.Bad("errEmail") }
        "ifsc" -> spellOut(text).let { if (Regex("^[A-Z]{4}0[A-Z0-9]{6}$").matches(it)) Checked.Ok(it) else Checked.Bad("errIfsc") }
        "pan" -> spellOut(text).let { if (panValid(it)) Checked.Ok(it) else Checked.Bad("errPan") }
        "number" -> parseAmount(text).let { if (it.isEmpty() || it.length > 18) Checked.Bad("errNumber") else Checked.Ok(it) }
        "name" -> {
            val v = text.replace(Regex("[0-9०-९_@#$%^*=+<>{}\\[\\]|\\\\~`\"]"), " ").replace(Regex("\\s+"), " ").trim().uppercase()
            if (v.length < 2 || !v.any { it.isLetter() }) Checked.Bad("errName") else Checked.Ok(v)
        }
        "choice" -> matchOption(field, text)?.let { Checked.Ok(it.en) } ?: Checked.Bad("errChoice")
        else -> Checked.Ok(text.replace(Regex("\\s+"), " ").uppercase()) // forms ask for BLOCK LETTERS
    }
}

/** Age in whole years from "DD/MM/YYYY", or null if it cannot be worked out. */
fun ageFromDob(dob: String?, now: LocalDate = LocalDate.now()): Int? {
    val m = Regex("^(\\d{2})/(\\d{2})/(\\d{4})$").find(dob.orEmpty()) ?: return null
    val (d, mo, y) = m.destructured.toList().map { it.toInt() }
    var age = now.year - y
    if (now.monthValue < mo || (now.monthValue == mo && now.dayOfMonth < d)) age -= 1
    return if (age in 0..130) age else null
}

private val ONES = listOf("", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten", "Eleven", "Twelve",
    "Thirteen", "Fourteen", "Fifteen", "Sixteen", "Seventeen", "Eighteen", "Nineteen")
private val TENS = listOf("", "", "Twenty", "Thirty", "Forty", "Fifty", "Sixty", "Seventy", "Eighty", "Ninety")
private fun below100(n: Int): String = if (n < 20) ONES[n] else TENS[n / 10] + (if (n % 10 != 0) " " + ONES[n % 10] else "")
private fun below1000(n: Int): String = if (n >= 100) "${ONES[n / 100]} Hundred" + (if (n % 100 != 0) " " + below100(n % 100) else "") else below100(n)

/**
 * 50000 -> "FIFTY THOUSAND RUPEES ONLY" (Indian system: thousand, lakh, crore). null if not a sensible amount.
 * bare: the form already prints "Rupees" and "Only" around the blank. rupees: still add "Rupees" after the amount.
 */
fun amountInWords(value: String?, bare: Boolean = false, rupees: Boolean = false): String? {
    val n = value?.toLongOrNull() ?: return null
    if (n <= 0 || n >= 10_000_000_000L) return null
    val parts = mutableListOf<String>()
    val crore = (n / 10_000_000).toInt()
    val lakh = ((n % 10_000_000) / 100_000).toInt()
    val thousand = ((n % 100_000) / 1_000).toInt()
    val rest = (n % 1_000).toInt()
    if (crore != 0) parts += "${below1000(crore)} Crore"
    if (lakh != 0) parts += "${below100(lakh)} Lakh"
    if (thousand != 0) parts += "${below100(thousand)} Thousand"
    if (rest != 0) parts += below1000(rest)
    val words = parts.joinToString(" ")
    return (if (bare) (if (rupees) "$words Rupees" else words) else "$words Rupees Only").uppercase()
}

fun todayDdMmYyyy(now: LocalDate = LocalDate.now()): String = "${pad2(now.dayOfMonth)}/${pad2(now.monthValue)}/${now.year}"

/** Text shown to the person and drawn on the form. */
fun displayValue(field: Field, value: String?): String {
    if (value.isNullOrEmpty()) return ""
    return when (field.type) {
        "aadhaar" -> value.replace(Regex("(\\d{4})(?=\\d)"), "$1 ")
        "phone" -> value.replace(Regex("(\\d{5})(?=\\d)"), "$1 ")
        else -> value
    }
}

/** Choice answers are stored in English; show the Hindi label when the UI is in Hindi. */
fun localValue(field: Field, value: String?, lang: Lang): String {
    if (field.type == "choice" && lang == Lang.HI) field.options.firstOrNull { it.en == value }?.let { return it.hi }
    return displayValue(field, value)
}
