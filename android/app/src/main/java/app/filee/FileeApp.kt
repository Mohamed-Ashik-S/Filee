package app.filee

import android.app.Activity
import android.content.ActivityNotFoundException
import android.speech.RecognizerIntent
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.lifecycle.viewmodel.compose.viewModel
import app.filee.engine.CONFIRM_TYPES
import app.filee.engine.Field
import app.filee.engine.FormSkill
import app.filee.engine.Lang
import app.filee.engine.Messages
import app.filee.engine.Session
import app.filee.engine.displayValue
import app.filee.engine.localValue
import app.filee.engine.matchForm
import app.filee.engine.speakableDigits

@Composable
fun FileeApp(vm: FileeViewModel = viewModel()) {
    val context = LocalContext.current
    val speaker = remember { Speaker(context) }
    DisposableEffect(Unit) { onDispose { speaker.shutdown() } }

    Surface(Modifier.fillMaxSize().safeDrawingPadding()) {
        val session = vm.session
        val turn = vm.turn
        if (session == null || turn == null) {
            HomeScreen(vm.forms, vm.lang, onLang = { vm.lang = it }, onOpen = vm::open)
        } else {
            BackHandler { speaker.stop(); vm.home() }
            LaunchedEffect(vm.turnCount, vm.lang) { speaker.speak(spokenText(turn, vm.lang), vm.lang) }
            FillScreen(session, turn, vm.lang, onLang = { vm.lang = it }, onAnswer = vm::answer, onEdit = vm::edit, onHome = { speaker.stop(); vm.home() })
        }
    }
}

@Composable
private fun LangToggle(lang: Lang, onLang: (Lang) -> Unit) {
    TextButton(onClick = { onLang(if (lang == Lang.EN) Lang.HI else Lang.EN) }) {
        Text(if (lang == Lang.EN) "हिंदी" else "English")
    }
}

// ---------------- Home ----------------

@Composable
private fun HomeScreen(forms: List<FormSkill>, lang: Lang, onLang: (Lang) -> Unit, onOpen: (FormSkill) -> Unit) {
    var query by rememberSaveable { mutableStateOf("") }
    var noMatch by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("Filee", style = MaterialTheme.typography.headlineLarge, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
            LangToggle(lang, onLang)
        }
        Text(UiText.get("tagline", lang), style = MaterialTheme.typography.bodyLarge)

        Text(UiText.get("whichForm", lang), style = MaterialTheme.typography.titleMedium)
        val find = {
            val f = matchForm(forms, query)
            noMatch = f == null
            if (f != null) onOpen(f)
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            OutlinedTextField(
                value = query, onValueChange = { query = it; noMatch = false }, singleLine = true, modifier = Modifier.weight(1f),
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search), keyboardActions = KeyboardActions(onSearch = { find() }),
            )
            Spacer(Modifier.width(8.dp))
            Button(onClick = find) { Text(UiText.get("find", lang)) }
        }
        if (noMatch) Text(UiText.get("noMatch", lang), color = MaterialTheme.colorScheme.error)

        Text(UiText.get("library", lang), style = MaterialTheme.typography.titleMedium)
        for (form in forms) FormCard(form, lang, onOpen)

        Card(Modifier.fillMaxWidth()) {
            Column(Modifier.padding(16.dp)) {
                Text(UiText.get("photo", lang), style = MaterialTheme.typography.titleSmall)
                Text(UiText.get("photoSoon", lang), style = MaterialTheme.typography.bodySmall)
            }
        }
    }
}

@Composable
private fun FormCard(form: FormSkill, lang: Lang, onOpen: (FormSkill) -> Unit) {
    Card(onClick = { onOpen(form) }, modifier = Modifier.fillMaxWidth()) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(form.title.get(lang), style = MaterialTheme.typography.titleMedium)
            if (form.sample) Text(UiText.get("sample", lang), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.secondary)
            if (form.bring.isNotEmpty()) {
                Text(UiText.get("keepReady", lang) + ": " + form.bring.joinToString(", ") { it.get(lang) }, style = MaterialTheme.typography.bodySmall)
            }
        }
    }
}

// ---------------- Filling ----------------

/** What the phone says for a turn: the notice (error, help...) then the prompt. */
private fun spokenText(turn: Session.Turn, lang: Lang): String = listOfNotNull(noticeText(turn, lang), promptText(turn.prompt, lang)).joinToString(" ")

private fun noticeText(turn: Session.Turn, lang: Lang): String? {
    val key = turn.notice ?: return null
    if (key == "help") return (turn.prompt as? Session.Prompt.Ask)?.field?.help?.get(lang)
    return Messages.get(key, lang)
}

private fun promptText(p: Session.Prompt, lang: Lang): String = when (p) {
    is Session.Prompt.Ask -> p.field.question.get(lang)
    is Session.Prompt.Confirm -> Messages.get("confirmSpeak", lang, "digits" to speakableDigits(p.value))
    Session.Prompt.Review -> Messages.get("reviewIntro", lang) + " " + Messages.get("reviewLead", lang)
    Session.Prompt.Finished -> Messages.get("finished", lang)
}

@Composable
private fun FillScreen(
    session: Session, turn: Session.Turn, lang: Lang,
    onLang: (Lang) -> Unit, onAnswer: (String) -> Unit, onEdit: (String) -> Unit, onHome: () -> Unit,
) {
    val form = session.form
    val prompt = turn.prompt
    val values = session.values()
    val asking = (prompt as? Session.Prompt.Ask)?.field ?: (prompt as? Session.Prompt.Confirm)?.field

    Column(Modifier.fillMaxSize().imePadding()) {
        Row(Modifier.padding(horizontal = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            TextButton(onClick = onHome) { Text("←") }
            Text(form.title.get(lang), style = MaterialTheme.typography.titleMedium, modifier = Modifier.weight(1f))
            LangToggle(lang, onLang)
        }
        Box(Modifier.fillMaxWidth().heightIn(max = if (prompt == Session.Prompt.Finished) 480.dp else 260.dp), contentAlignment = Alignment.Center) {
            FormPreview(form, values, lang, highlight = asking?.box)
        }
        HorizontalDivider()
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            noticeText(turn, lang)?.let { msg ->
                val isError = turn.notice?.startsWith("err") == true || turn.notice == "reviewNoMatch"
                Text(msg, color = if (isError) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.onSurface)
            }
            when (prompt) {
                is Session.Prompt.Ask -> AskPanel(form, prompt.field, lang, onAnswer)
                is Session.Prompt.Confirm -> ConfirmPanel(prompt, lang, onAnswer)
                Session.Prompt.Review -> ReviewPanel(session, lang, onAnswer, onEdit)
                Session.Prompt.Finished -> FinishedPanel(session, lang, onHome)
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun AskPanel(form: FormSkill, field: Field, lang: Lang, onAnswer: (String) -> Unit) {
    val n = form.askable.indexOf(field) + 1
    Text(UiText.get("question", lang, "n" to n, "total" to form.askable.size), style = MaterialTheme.typography.labelMedium)
    Text(field.question.get(lang), style = MaterialTheme.typography.headlineSmall)
    if (field.helpOpen) field.help?.let { Text(it.get(lang), style = MaterialTheme.typography.bodyMedium) }

    if (field.type == "choice") {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            field.options.forEach { o -> OutlinedButton(onClick = { onAnswer(o.en) }) { Text(if (lang == Lang.HI) o.hi.ifBlank { o.en } else o.en) } }
        }
    }
    AnswerInput(lang, numeric = field.type in setOf("phone", "aadhaar", "pincode", "number"), onAnswer = onAnswer)
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        TextButton(onClick = { onAnswer("repeat") }) { Text(UiText.get("repeat", lang)) }
        TextButton(onClick = { onAnswer("back") }) { Text(UiText.get("back", lang)) }
        if (field.help != null) TextButton(onClick = { onAnswer("help") }) { Text(UiText.get("help", lang)) }
        TextButton(onClick = { onAnswer("i dont know") }) { Text(UiText.get("dontKnow", lang)) }
        TextButton(onClick = { onAnswer("skip") }) { Text(UiText.get("skip", lang)) }
    }
}

@Composable
private fun ConfirmPanel(p: Session.Prompt.Confirm, lang: Lang, onAnswer: (String) -> Unit) {
    Text(p.field.label.get(lang), style = MaterialTheme.typography.labelLarge)
    Text(displayValue(p.field, p.value), style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold)
    Text(Messages.get("confirmSpeak", lang, "digits" to displayValue(p.field, p.value)))
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Button(onClick = { onAnswer("yes") }, modifier = Modifier.weight(1f)) { Text(UiText.get("yes", lang)) }
        OutlinedButton(onClick = { onAnswer("no") }, modifier = Modifier.weight(1f)) { Text(UiText.get("no", lang)) }
    }
    AnswerInput(lang, numeric = p.field.type in CONFIRM_TYPES && p.field.type != "ifsc" && p.field.type != "pan", onAnswer = onAnswer)
}

@Composable
private fun ReviewPanel(session: Session, lang: Lang, onAnswer: (String) -> Unit, onEdit: (String) -> Unit) {
    val values = session.values()
    Text(Messages.get("reviewHeading", lang), style = MaterialTheme.typography.headlineSmall)
    Text(Messages.get("reviewLead", lang), style = MaterialTheme.typography.bodyMedium)
    session.form.fields.forEachIndexed { i, f ->
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text("${i + 1}. ${f.label.get(lang)}", style = MaterialTheme.typography.labelMedium)
                val v = values[f.id]
                Text(if (v == null) UiText.get("notAnswered", lang) else localValue(f, v, lang),
                    color = if (v == null) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.onSurface)
            }
            if (f.derive?.kind != "today") TextButton(onClick = { onEdit(f.id) }) { Text(UiText.get("change", lang)) }
        }
    }
    Button(onClick = { onAnswer("yes") }, modifier = Modifier.fillMaxWidth()) { Text(UiText.get("allCorrect", lang)) }
    AnswerInput(lang, numeric = false, onAnswer = onAnswer)
}

@Composable
private fun FinishedPanel(session: Session, lang: Lang, onHome: () -> Unit) {
    val values = session.finalValues()
    Text(UiText.get("answerList", lang), style = MaterialTheme.typography.titleMedium)
    session.form.fields.forEachIndexed { i, f ->
        values[f.id]?.let { Text("${i + 1}. ${f.label.get(lang)}: ${localValue(f, it, lang)}") }
    }
    if (session.form.handSteps.isNotEmpty()) {
        Text(UiText.get("byHand", lang), style = MaterialTheme.typography.titleMedium)
        session.form.handSteps.forEach { Text("• ${it.text.get(lang)}") }
    }
    val later = session.laterFields()
    if (later.isNotEmpty()) {
        Text(UiText.get("stillToFind", lang), style = MaterialTheme.typography.titleMedium)
        later.forEach { f -> Text("• ${f.label.get(lang)}" + (f.help?.let { " — ${it.get(lang)}" } ?: "")) }
    }
    Button(onClick = onHome, modifier = Modifier.fillMaxWidth()) { Text(UiText.get("newForm", lang)) }
}

/** Typing box, send button and mic button. Voice goes through the phone's offline speech recognition. */
@Composable
private fun AnswerInput(lang: Lang, numeric: Boolean, onAnswer: (String) -> Unit) {
    var text by rememberSaveable { mutableStateOf("") }
    var noVoice by remember { mutableStateOf(false) }
    val listen = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) { r ->
        val heard = r.data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull()
        if (r.resultCode == Activity.RESULT_OK && !heard.isNullOrBlank()) onAnswer(heard)
    }
    val send = { if (text.isNotBlank()) { onAnswer(text); text = "" } }
    Row(verticalAlignment = Alignment.CenterVertically) {
        OutlinedTextField(
            value = text, onValueChange = { text = it }, singleLine = true, modifier = Modifier.weight(1f),
            placeholder = { Text(UiText.get("typeAnswer", lang)) },
            keyboardOptions = KeyboardOptions(keyboardType = if (numeric) KeyboardType.Number else KeyboardType.Text, imeAction = ImeAction.Send),
            keyboardActions = KeyboardActions(onSend = { send() }),
        )
        Spacer(Modifier.width(8.dp))
        Button(onClick = send) { Text(UiText.get("send", lang)) }
    }
    Button(
        onClick = { try { listen.launch(listenIntent(lang)) } catch (_: ActivityNotFoundException) { noVoice = true } },
        modifier = Modifier.fillMaxWidth(),
    ) { Text("🎤 " + UiText.get("speak", lang)) }
    if (noVoice) Text(UiText.get("noVoice", lang), color = MaterialTheme.colorScheme.error)
}
