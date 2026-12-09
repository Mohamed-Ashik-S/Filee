package app.filee.engine

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

// The form skill format, shared with the web version (public/forms/*.json). Written once, read by both apps.

enum class Lang(val code: String) { EN("en"), HI("hi") }

@Serializable
data class Text(val en: String = "", val hi: String = "") {
    fun get(lang: Lang): String = if (lang == Lang.HI && hi.isNotBlank()) hi else en
}

/** A rectangle as fractions of the form image (0..1), top-left origin. */
@Serializable
data class Box(val x: Double, val y: Double, val w: Double, val h: Double) {
    fun insidePage(): Boolean = x >= 0 && y >= 0 && w > 0 && h > 0 && x + w <= 1.0001 && y + h <= 1.0001
}

@Serializable
data class Option(val en: String, val hi: String = "", val aliases: List<String> = emptyList())

/** A field whose value is worked out by code from another answer, never asked. */
@Serializable
data class Derive(
    val from: String? = null,
    @SerialName("as") val kind: String,
    val bare: Boolean = false,
    val rupees: Boolean = false,
)

@Serializable
data class Field(
    val id: String,
    val type: String,
    val label: Text,
    val question: Text = Text(),
    val box: Box,
    val options: List<Option> = emptyList(),
    val optionBoxes: Map<String, Box> = emptyMap(),
    val cells: Int? = null,
    val rows: List<Box> = emptyList(),
    val help: Text? = null,
    val helpOpen: Boolean = false,
    val derive: Derive? = null,
    val erase: Boolean = false,
)

@Serializable
data class HandStep(val id: String, val label: Text, val box: Box, val text: Text)

@Serializable
data class Source(val name: String, val url: String = "")

@Serializable
data class FormSkill(
    val id: String,
    val title: Text,
    val keywords: List<String> = emptyList(),
    val sample: Boolean = true,
    val badges: Boolean = true,
    val image: String,
    val source: Source? = null,
    val bring: List<Text> = emptyList(),
    val handSteps: List<HandStep> = emptyList(),
    val fields: List<Field>,
) {
    /** Fields the person is asked about (derived fields are filled by code). */
    val askable: List<Field> get() = fields.filter { it.derive == null }
}

object Skills {
    /** Library order: the real forms first, then our own sample layouts (same as forms.js). */
    val LIBRARY_IDS = listOf("manipur-old-age-pension", "au-withdrawal-slip", "bank-account", "old-age-pension")

    private val json = Json { ignoreUnknownKeys = true }

    fun parse(text: String): FormSkill = json.decodeFromString(FormSkill.serializer(), text)

    /**
     * Problems that make a skill unsafe to use: empty list means it is fine. The same checks run on
     * skills from the library and, later, on forms read from a photo by the vision model.
     */
    fun problems(form: FormSkill): List<String> {
        val out = mutableListOf<String>()
        if (form.fields.isEmpty()) out += "no fields"
        val ids = mutableSetOf<String>()
        for (f in form.fields) {
            if (!ids.add(f.id)) out += "duplicate id ${f.id}"
            if (f.type !in FIELD_TYPES) out += "unknown type ${f.type} in ${f.id}"
            if (f.label.en.isBlank() || f.label.hi.isBlank()) out += "label missing a language in ${f.id}"
            if (f.derive == null && (f.question.en.isBlank() || f.question.hi.isBlank())) out += "question missing a language in ${f.id}"
            if (!f.box.insidePage()) out += "box out of range in ${f.id}"
            if (f.rows.any { !it.insidePage() }) out += "row box out of range in ${f.id}"
            if (f.type == "choice" && f.options.size < 2) out += "choice ${f.id} needs at least 2 options"
            for ((name, b) in f.optionBoxes) {
                if (f.options.none { it.en == name }) out += "tick box $name is not an option of ${f.id}"
                if (!b.insidePage()) out += "tick box out of range in ${f.id}"
            }
            f.help?.let { if (it.en.isBlank() || it.hi.isBlank()) out += "help missing a language in ${f.id}" }
            f.derive?.let { d ->
                if (d.kind !in DERIVE_KINDS) out += "unknown derive ${d.kind} in ${f.id}"
                if (d.kind != "today" && form.fields.none { it.id == d.from }) out += "derive source ${d.from} missing for ${f.id}"
            }
        }
        for (s in form.handSteps) if (!s.box.insidePage()) out += "hand step ${s.id} box out of range"
        return out
    }

    val FIELD_TYPES = setOf("text", "name", "date", "choice", "phone", "aadhaar", "pincode", "email", "ifsc", "number", "pan")
    val DERIVE_KINDS = setOf("age", "words", "today")
}

/** Best library form for what the person said ("I need a pension form"), or null. Port of forms.js matchForm. */
fun matchForm(forms: List<FormSkill>, text: String): FormSkill? {
    fun norm(s: String) = s.lowercase().replace(Regex("[.,!?।\"'’]"), " ").replace(Regex("\\s+"), " ").trim()
    val q = norm(text)
    if (q.isEmpty()) return null
    var best: FormSkill? = null
    var bestScore = 0
    for (form in forms) {
        var score = 0
        for (kw in form.keywords) {
            val k = norm(kw)
            if (k.isNotEmpty() && q.contains(k)) score += k.length + 3
        }
        for (w in norm("${form.title.en} ${form.title.hi}").split(' ')) {
            if (w.length > 3 && q.contains(w)) score += 1
        }
        if (score > bestScore) { bestScore = score; best = form }
    }
    return best
}
