package app.filee

import android.content.Context
import android.content.Intent
import android.speech.RecognizerIntent
import android.speech.tts.TextToSpeech
import app.filee.engine.Lang
import java.util.Locale

// Voice for the Basic tier: the phone's own speech services, which work offline once the language pack is on the
// phone. The Phase 2 models (sherpa-onnx speech to text and voices, plan 5.4 and 5.6) will replace these; the
// phone's voices stay as the fallback.

fun Lang.locale(): Locale = Locale.forLanguageTag(if (this == Lang.HI) "hi-IN" else "en-IN")

/** Reads text aloud with the phone's text-to-speech. */
class Speaker(context: Context) : TextToSpeech.OnInitListener {
    private val tts = TextToSpeech(context.applicationContext, this)
    private var ready = false
    private var queued: Pair<String, Lang>? = null

    override fun onInit(status: Int) {
        ready = status == TextToSpeech.SUCCESS
        queued?.let { (text, lang) -> speak(text, lang) }
        queued = null
    }

    fun speak(text: String, lang: Lang) {
        if (text.isBlank()) return
        if (!ready) { queued = text to lang; return }
        tts.language = lang.locale()
        tts.speak(text, TextToSpeech.QUEUE_FLUSH, null, "filee")
    }

    fun stop() { if (ready) tts.stop() }

    fun shutdown() = tts.shutdown()
}

/** The system speech-recognition screen, asked to stay on the phone. */
fun listenIntent(lang: Lang): Intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
    putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
    putExtra(RecognizerIntent.EXTRA_LANGUAGE, lang.locale().toLanguageTag())
    putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
    putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
}
