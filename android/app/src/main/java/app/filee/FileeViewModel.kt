package app.filee

import android.app.Application
import android.util.Log
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.AndroidViewModel
import app.filee.engine.FormSkill
import app.filee.engine.Lang
import app.filee.engine.Session
import app.filee.engine.Skills

/** App state. Holds the one Session (single source of truth for answers) across screen rotations. */
class FileeViewModel(app: Application) : AndroidViewModel(app) {

    /** The built-in library, read from assets/forms (copied from public/forms at build time). Broken skills are left out. */
    val forms: List<FormSkill> = Skills.LIBRARY_IDS.mapNotNull { id ->
        runCatching {
            val form = Skills.parse(app.assets.open("forms/$id.json").bufferedReader().use { it.readText() })
            val problems = Skills.problems(form)
            if (problems.isNotEmpty()) error(problems.joinToString())
            form
        }.onFailure { Log.w("Filee", "Skipping form $id: ${it.message}") }.getOrNull()
    }

    var lang by mutableStateOf(Lang.EN)

    var session by mutableStateOf<Session?>(null)
        private set

    var turn by mutableStateOf<Session.Turn?>(null)
        private set

    /** Goes up on every turn, even when the turn is the same as before (for "repeat"), so the UI speaks again. */
    var turnCount by mutableIntStateOf(0)
        private set

    fun open(form: FormSkill) {
        val s = Session(form)
        session = s
        show(s.current)
    }

    fun answer(text: String) {
        val s = session ?: return
        if (text.isBlank()) return
        show(s.handle(text))
    }

    fun edit(fieldId: String) {
        val s = session ?: return
        show(s.edit(fieldId))
    }

    fun home() {
        session = null
        turn = null
    }

    private fun show(t: Session.Turn) {
        turn = t
        turnCount++
    }
}
