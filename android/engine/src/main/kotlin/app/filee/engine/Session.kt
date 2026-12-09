package app.filee.engine

import java.time.LocalDate

/**
 * One form being filled: the single source of truth for answers and pending confirmations (plan section 4).
 *
 * This is the guided flow (Basic tier: fixed questions, no AI model). The agent tier will drive the same session
 * through tools, so the rules below hold whatever is talking to the person:
 *  - every answer is checked by code (validateAnswer) before it is kept;
 *  - numbers and codes (CONFIRM_TYPES) are kept only after a yes to the read-back;
 *  - the form is final only after a yes at the review.
 */
class Session(val form: FormSkill, private val today: () -> LocalDate = { LocalDate.now() }) {

    sealed interface Prompt {
        data class Ask(val field: Field) : Prompt
        /** Read the value back and wait for yes or no. */
        data class Confirm(val field: Field, val value: String) : Prompt
        data object Review : Prompt
        data object Finished : Prompt
    }

    /** What to show or say now. [notice] is a message key (an error, "laterNoted", "help", ...), or null. */
    data class Turn(val prompt: Prompt, val notice: String? = null)

    private val askable = form.askable
    private val answers = linkedMapOf<String, String>()
    private val later = linkedSetOf<String>()
    private var index = 0
    private var pending: String? = null
    private var backToReview = false
    private var finished = false

    var current: Turn = start()
        private set

    private fun start(): Turn = if (askable.isEmpty()) Turn(Prompt.Review) else Turn(Prompt.Ask(askable[0]))

    val isFinished: Boolean get() = finished

    /** Answers given so far plus the values code works out (age, amount in words, today's date). By field id. */
    fun values(): Map<String, String> {
        val out = LinkedHashMap<String, String>()
        for (f in form.fields) {
            val v = f.derive?.let { derived(it) } ?: answers[f.id]
            if (!v.isNullOrEmpty()) out[f.id] = v
        }
        return out
    }

    /** The answers to put on the form. Only after the person said yes at the review. */
    fun finalValues(): Map<String, String> {
        check(finished) { "The form is not final until the person confirms the review" }
        return values()
    }

    /** Fields left for later ("I don't know", skipped), to list at the end. */
    fun laterFields(): List<Field> = askable.filter { it.id in later && it.id !in answers }

    private fun derived(d: Derive): String? = when (d.kind) {
        "age" -> ageFromDob(answers[d.from], today())?.toString()
        "words" -> amountInWords(answers[d.from], bare = d.bare, rupees = d.rupees)
        "today" -> todayDdMmYyyy(today())
        else -> null
    }

    /** Handle one thing the person said or typed. */
    fun handle(input: String): Turn {
        current = when (val p = current.prompt) {
            is Prompt.Ask -> onAnswer(p.field, input)
            is Prompt.Confirm -> onConfirm(p, input)
            Prompt.Review -> onReview(input)
            Prompt.Finished -> current
        }
        return current
    }

    /** Jump to a field, as from a Change button on the review. Comes back to the review afterwards. */
    fun edit(fieldId: String): Turn {
        if (finished) return current
        val target = sourceOf(fieldId) ?: return current
        index = askable.indexOf(target)
        pending = null
        backToReview = true
        current = Turn(Prompt.Ask(target))
        return current
    }

    /** A derived field is changed through the answer it comes from (change age -> date of birth). */
    private fun sourceOf(fieldId: String): Field? {
        val f = form.fields.firstOrNull { it.id == fieldId } ?: return null
        val from = f.derive?.from
        if (f.derive != null) return if (from == null) null else askable.firstOrNull { it.id == from }
        return f
    }

    private fun onAnswer(field: Field, input: String): Turn {
        when (parseCommand(input)) {
            Command.REPEAT -> return Turn(Prompt.Ask(field))
            Command.HELP -> return Turn(Prompt.Ask(field), if (field.help != null) "help" else "noHelp")
            Command.SKIP -> { later += field.id; return next() }
            Command.LATER -> { later += field.id; return next("laterNoted") }
            Command.BACK -> {
                if (index > 0) index--
                return Turn(Prompt.Ask(askable[index]))
            }
            else -> Unit // YES / NO / null: treat as an answer ("No" can be a real answer on a text field)
        }
        return when (val r = validateAnswer(field, input, today())) {
            is Checked.Bad -> Turn(Prompt.Ask(field), r.error)
            is Checked.Ok -> if (field.type in CONFIRM_TYPES) {
                pending = r.value
                Turn(Prompt.Confirm(field, r.value))
            } else {
                keep(field, r.value)
                next()
            }
        }
    }

    private fun onConfirm(p: Prompt.Confirm, input: String): Turn = when (parseCommand(input)) {
        Command.YES -> { keep(p.field, p.value); next() }
        Command.NO -> { pending = null; Turn(Prompt.Ask(p.field), "sayAgain") }
        Command.REPEAT -> Turn(p)
        else -> {
            // The person said the number again instead of yes / no: check it and read it back again.
            pending = null
            onAnswer(p.field, input)
        }
    }

    private fun onReview(input: String): Turn {
        val cmd = parseCommand(input)
        if (cmd == Command.YES) {
            if (answers.isEmpty()) return Turn(Prompt.Review, "reviewNeedAny")
            finished = true
            return Turn(Prompt.Finished)
        }
        if (cmd == Command.REPEAT) return Turn(Prompt.Review)
        val i = findFieldByText(form.fields, input)
        if (i >= 0 && (isChangeRequest(input) || cmd == null)) {
            val t = edit(form.fields[i].id)
            if (t.prompt is Prompt.Ask) return t
        }
        return Turn(Prompt.Review, "reviewNoMatch")
    }

    private fun keep(field: Field, value: String) {
        answers[field.id] = value
        later -= field.id
        pending = null
    }

    private fun next(notice: String? = null): Turn {
        if (backToReview) { backToReview = false; return Turn(Prompt.Review, notice) }
        index++
        return if (index >= askable.size) Turn(Prompt.Review, notice) else Turn(Prompt.Ask(askable[index]), notice)
    }
}
