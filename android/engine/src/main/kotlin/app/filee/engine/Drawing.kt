package app.filee.engine

// Where and how each answer goes on the form image. Port of the layout rules in public/js/render.js.
// Pure: returns drawing operations in page fractions; the app paints them on its canvas (or a PDF page).

sealed interface DrawOp {
    val fieldId: String
    /** Cover a printed placeholder (such as DD | MM | YYYY) with white before writing. */
    data class Erase(override val fieldId: String, val box: Box) : DrawOp
    /** Tick a printed tick box. */
    data class Tick(override val fieldId: String, val box: Box) : DrawOp
    /** One character per cell, [count] equal cells across [box]. */
    data class Cells(override val fieldId: String, val text: String, val box: Box, val count: Int) : DrawOp
    /** Free text, shrunk to fit [box]. */
    data class Fitted(override val fieldId: String, val text: String, val box: Box) : DrawOp
}

/** What goes in the cells: dates lose their slashes, everything else loses spaces. */
fun cellChars(field: Field, value: String): String =
    if (field.type == "date") value.replace("/", "") else value.replace(Regex("\\s+"), "")

/** Split text into rows of at most [n] characters, breaking at spaces where possible. */
fun splitForCells(text: String, n: Int): List<String> {
    val rows = mutableListOf<String>()
    var row = ""
    for (word in text.split(Regex("\\s+")).filter { it.isNotEmpty() }) {
        var w = word
        while (w.length > n) { // a very long word is cut at the cell limit
            if (row.isNotEmpty()) { rows += row; row = "" }
            rows += w.take(n)
            w = w.drop(n)
        }
        if (w.isEmpty()) continue
        row = when {
            row.isEmpty() -> w
            row.length + 1 + w.length <= n -> "$row $w"
            else -> { rows += row; w }
        }
    }
    if (row.isNotEmpty()) rows += row
    return rows
}

/** Drawing operations for every answered field of [form]. [values] are by field id, as Session.values(). */
fun layoutAnswers(form: FormSkill, values: Map<String, String>): List<DrawOp> {
    val ops = mutableListOf<DrawOp>()
    for (field in form.fields) {
        val value = values[field.id]
        if (value.isNullOrEmpty()) continue
        if (field.erase) ops += DrawOp.Erase(field.id, field.box)

        field.optionBoxes[value]?.let { ops += DrawOp.Tick(field.id, it); continue }

        val cells = field.cells ?: 0
        if (field.rows.isNotEmpty() && cells > 0) {
            // Multi-row cell blocks (address): fill row by row
            val rows = splitForCells(value.uppercase(), cells)
            if (rows.size <= field.rows.size) {
                rows.forEachIndexed { r, text -> ops += DrawOp.Cells(field.id, text, field.rows[r], cells) }
            } else {
                // Too long for the cells: write it freely across the rows instead of cutting it off
                val first = field.rows.first()
                val last = field.rows.last()
                ops += DrawOp.Fitted(field.id, value, Box(first.x, first.y, first.w, last.y + last.h - first.y))
            }
            continue
        }
        val chars = if (cells > 0) cellChars(field, value) else ""
        ops += when {
            cells > 0 && chars.length <= cells -> DrawOp.Cells(field.id, chars, field.box, cells)
            // Longer than the printed boxes: one character per slot, evenly spread across the row
            cells > 0 -> DrawOp.Cells(field.id, chars, field.box, chars.length)
            else -> DrawOp.Fitted(field.id, displayValue(field, value), field.box)
        }
    }
    return ops
}
