package app.filee.filee

import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.os.Build
import android.os.Bundle
import android.os.ParcelFileDescriptor
import android.os.SystemClock
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer as PlatformRecognizer
import android.util.Log
import com.google.mlkit.genai.common.DownloadStatus
import com.google.mlkit.genai.common.FeatureStatus
import com.google.mlkit.genai.common.GenAiException
import com.google.mlkit.genai.common.audio.AudioSource
import com.google.mlkit.genai.speechrecognition.SpeechRecognition
import com.google.mlkit.genai.speechrecognition.SpeechRecognizer
import com.google.mlkit.genai.speechrecognition.SpeechRecognizerOptions
import com.google.mlkit.genai.speechrecognition.SpeechRecognizerResponse
import com.google.mlkit.genai.speechrecognition.speechRecognizerOptions
import com.google.mlkit.genai.speechrecognition.speechRecognizerRequest
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import java.io.File
import java.io.FileOutputStream
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.Locale
import kotlin.coroutines.resume

/**
 * Speech lab: records one sentence to a WAV file (16 kHz, mono, 16-bit), then runs the same file through
 * - "android": the phone's on-device SpeechRecognizer (what the app uses today, through speech_to_text), fed the
 *   file through EXTRA_AUDIO_SOURCE (Android 13+), and
 * - "aicore-advanced" / "aicore-basic": ML Kit GenAI speech recognition (AICore), MODE_ADVANCED is Gemini based.
 * Channel "filee/speech". Methods:
 *  - record {path}           starts recording; stop -> {ms}
 *  - play {path}             plays a recording
 *  - status {mode, locale}   -> {status} for AICore
 *  - download {mode, locale} -> {status}
 *  - recognize {engine, locale, path} -> {text, ms}
 */
class SpeechBridge(private val context: Context, messenger: BinaryMessenger) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val channel = MethodChannel(messenger, "filee/speech")
    private val clients = mutableMapOf<String, SpeechRecognizer>()
    private var recorder: Recorder? = null
    private var player: MediaPlayer? = null
    private var live: Live? = null

    private class Live {
        @Volatile var stopRequested = false
    }

    init {
        channel.setMethodCallHandler { call, result ->
            scope.launch {
                try {
                    result.success(handle(call))
                } catch (e: UnavailableException) {
                    result.error("unavailable", e.message, null)
                } catch (e: GenAiException) {
                    Log.w(TAG, "${call.method} failed", e)
                    result.error("genai_${e.errorCode}", e.message ?: "GenAI error ${e.errorCode}", null)
                } catch (e: Exception) {
                    Log.w(TAG, "${call.method} failed", e)
                    result.error("error", e.message ?: e.toString(), null)
                }
            }
        }
    }

    fun close() {
        channel.setMethodCallHandler(null)
        recorder?.stop()
        player?.release()
        clients.values.forEach { it.close() }
        clients.clear()
        scope.cancel()
    }

    private suspend fun handle(call: MethodCall): Any? {
        val path = call.argument<String>("path")
        val locale = call.argument<String>("locale") ?: "en-US"
        return when (call.method) {
            "record" -> {
                recorder?.stop()
                recorder = Recorder(File(path!!)).also { it.start() }
                null
            }
            "listen" -> listen(locale)
            "stopListen" -> {
                live?.stopRequested = true
                null
            }
            "stop" -> mapOf("ms" to (recorder?.stop() ?: 0L)).also { recorder = null }
            "play" -> {
                player?.release()
                player = MediaPlayer().apply { setDataSource(path); prepare(); start() }
                null
            }
            "status" -> mapOf("status" to statusName(client(call.argument<String>("mode") ?: "advanced", locale).checkStatus()))
            "download" -> {
                val c = client(call.argument<String>("mode") ?: "advanced", locale)
                var failure: GenAiException? = null
                c.download().collect { s ->
                    if (s is DownloadStatus.DownloadFailed) failure = s.e else Log.i(TAG, "download $s")
                }
                failure?.let { throw it }
                mapOf("status" to statusName(c.checkStatus()))
            }
            "recognize" -> {
                val engine = call.argument<String>("engine") ?: "android"
                val file = File(path!!)
                val t = SystemClock.elapsedRealtime()
                val text = withTimeout(30_000) {
                    when (engine) {
                        "android" -> platform(file, locale)
                        "aicore-advanced" -> aicore(client("advanced", locale), file)
                        "aicore-basic" -> aicore(client("basic", locale), file)
                        else -> throw IllegalArgumentException("unknown engine $engine")
                    }
                }
                mapOf("text" to text, "ms" to (SystemClock.elapsedRealtime() - t))
            }
            else -> throw IllegalArgumentException("unknown method ${call.method}")
        }
    }

    private fun client(mode: String, locale: String): SpeechRecognizer = clients.getOrPut("$mode/$locale") {
        SpeechRecognition.getClient(speechRecognizerOptions {
            this.locale = Locale.forLanguageTag(locale)
            preferredMode = if (mode == "basic") SpeechRecognizerOptions.Mode.MODE_BASIC else SpeechRecognizerOptions.Mode.MODE_ADVANCED
        })
    }

    /** AICore, one shot from the file. Joins the final text of every speech segment. */
    private suspend fun aicore(c: SpeechRecognizer, file: File): String {
        val status = c.checkStatus()
        if (status != FeatureStatus.AVAILABLE) throw IllegalStateException("AICore speech is ${statusName(status)}")
        val parts = mutableListOf<String>()
        val source = AudioSource.fromFile(file)
        try {
            c.startRecognition(speechRecognizerRequest { audioSource = source }).collect { r ->
                when (r) {
                    is SpeechRecognizerResponse.FinalTextResponse -> if (r.text.isNotBlank()) parts += r.text.trim()
                    is SpeechRecognizerResponse.ErrorResponse -> throw r.e
                    else -> {}
                }
            }
        } finally {
            source.close()
        }
        return parts.joinToString(" ")
    }

    /** The phone's on-device recognizer, fed the recording instead of the microphone (Android 13+). */
    private suspend fun platform(file: File, locale: String): String =
        platform(file.readBytes().let { it.copyOfRange(WAV_HEADER, it.size) }, locale)

    private suspend fun platform(audio: ByteArray, locale: String): String {
        if (Build.VERSION.SDK_INT < 33) throw IllegalStateException("needs Android 13 to read audio from a file")
        if (!PlatformRecognizer.isOnDeviceRecognitionAvailable(context)) throw IllegalStateException("no on-device recognizer")
        val pcm = audio + ByteArray(RATE * 2 * 3 / 2) // 1.5 s silence ends the turn
        val pipe = ParcelFileDescriptor.createPipe()
        val recognizer = PlatformRecognizer.createOnDeviceSpeechRecognizer(context)
        try {
            var partial = ""
            return suspendCancellableCoroutine { cont ->
                recognizer.setRecognitionListener(object : RecognitionListener {
                    override fun onResults(results: Bundle?) {
                        val all = results?.getStringArrayList(PlatformRecognizer.RESULTS_RECOGNITION)
                        Log.i(TAG, "android results $all (last partial \"$partial\")")
                        val text = all?.firstOrNull()?.takeIf { it.isNotBlank() } ?: partial
                        if (cont.isActive) cont.resume(text)
                    }
                    override fun onError(error: Int) {
                        Log.i(TAG, "android error $error")
                        // 7 = no match: nothing recognised, counts as an empty transcript
                        if (error == PlatformRecognizer.ERROR_NO_MATCH) {
                            if (cont.isActive) cont.resume("")
                        } else if (cont.isActive) cont.resumeWith(Result.failure(IllegalStateException("recognizer error $error")))
                    }
                    override fun onReadyForSpeech(params: Bundle?) { Log.i(TAG, "android ready") }
                    override fun onBeginningOfSpeech() { Log.i(TAG, "android speech begins") }
                    override fun onRmsChanged(rmsdB: Float) {}
                    override fun onBufferReceived(buffer: ByteArray?) {}
                    override fun onEndOfSpeech() { Log.i(TAG, "android speech ends") }
                    override fun onPartialResults(partialResults: Bundle?) {
                        partialResults?.getStringArrayList(PlatformRecognizer.RESULTS_RECOGNITION)?.firstOrNull()
                            ?.takeIf { it.isNotBlank() }?.let { partial = it }
                    }
                    override fun onEvent(eventType: Int, params: Bundle?) {}
                })
                val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                    putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                    putExtra(RecognizerIntent.EXTRA_LANGUAGE, locale)
                    putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                    putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE, pipe[0])
                    putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_CHANNEL_COUNT, 1)
                    putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_ENCODING, AudioFormat.ENCODING_PCM_16BIT)
                    putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_SAMPLING_RATE, RATE)
                }
                recognizer.startListening(intent)
                // Feed it at about real time, like a microphone would.
                scope.launch(Dispatchers.IO) {
                    try {
                        ParcelFileDescriptor.AutoCloseOutputStream(pipe[1]).use { out ->
                            val chunk = RATE * 2 / 10 // 100 ms
                            var i = 0
                            while (i < pcm.size) {
                                val n = minOf(chunk, pcm.size - i)
                                out.write(pcm, i, n)
                                i += n
                                Thread.sleep(100)
                            }
                        }
                    } catch (e: Exception) {
                        Log.w(TAG, "feeding the recognizer stopped", e)
                    }
                }
            }
        } finally {
            recognizer.destroy()
            pipe[0].close()
        }
    }

    /**
     * Live answer from the microphone, for the fill screen. One capture of the mic feeds AICore (advanced, streaming)
     * and is kept, so if AICore fails the phone's on-device recognizer hears the same audio and the user need not
     * repeat. Ends after a pause once something was said (1.2 s), when the user taps stop, after 8 s of nothing, or
     * after 20 s. Partial text goes to Dart as "partial". Returns {text, engine, ms, aicoreError?}.
     * Throws "unavailable" before using the mic when AICore speech is not ready for [locale].
     */
    @SuppressLint("MissingPermission") // the app asks for RECORD_AUDIO first (Voice.listen)
    private suspend fun listen(locale: String): Map<String, Any?> {
        val c = client("advanced", locale)
        val status = c.checkStatus()
        if (status != FeatureStatus.AVAILABLE) throw UnavailableException("AICore speech is ${statusName(status)}")
        live?.stopRequested = true
        val me = Live().also { live = it }
        val t = SystemClock.elapsedRealtime()
        val pipe = ParcelFileDescriptor.createPipe()
        val pcm = java.io.ByteArrayOutputStream()
        val min = AudioRecord.getMinBufferSize(RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
        val rec = AudioRecord(MediaRecorder.AudioSource.VOICE_RECOGNITION, RATE, AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT, maxOf(min, RATE))
        val capturing = java.util.concurrent.atomic.AtomicBoolean(true)
        rec.startRecording()
        val out = ParcelFileDescriptor.AutoCloseOutputStream(pipe[1])
        val capture = Thread {
            val buf = ByteArray(3200) // 100 ms
            try {
                while (capturing.get()) {
                    val n = rec.read(buf, 0, buf.size)
                    if (n > 0) {
                        synchronized(pcm) { pcm.write(buf, 0, n) }
                        out.write(buf, 0, n)
                    }
                }
            } catch (e: Exception) {
                Log.w(TAG, "mic to AICore stopped", e)
            } finally {
                try { out.close() } catch (_: Exception) {}
            }
        }.also { it.start() }

        val finals = mutableListOf<String>()
        var partial = ""
        var heardAt = 0L
        var error: Throwable? = null
        var done = false
        val source = AudioSource.fromPfd(pipe[0])
        val job = scope.launch {
            try {
                c.startRecognition(speechRecognizerRequest { audioSource = source }).collect { r ->
                    when (r) {
                        is SpeechRecognizerResponse.PartialTextResponse -> if (r.text.isNotBlank()) {
                            partial = r.text.trim()
                            heardAt = SystemClock.elapsedRealtime()
                            channel.invokeMethod("partial", (finals + partial).joinToString(" "))
                        }
                        is SpeechRecognizerResponse.FinalTextResponse -> {
                            if (r.text.isNotBlank()) finals += r.text.trim()
                            partial = ""
                            heardAt = SystemClock.elapsedRealtime()
                        }
                        is SpeechRecognizerResponse.ErrorResponse -> throw r.e
                        else -> {}
                    }
                }
            } catch (e: Exception) {
                if (e !is kotlinx.coroutines.CancellationException) error = e
            } finally {
                done = true
            }
        }
        try {
            while (!done && !me.stopRequested && error == null) {
                kotlinx.coroutines.delay(100)
                val now = SystemClock.elapsedRealtime()
                val said = finals.isNotEmpty() || partial.isNotEmpty()
                if (finals.isNotEmpty() && partial.isEmpty() && now - heardAt > 1200) break
                if (said && now - heardAt > 2500) break // a partial that never became final
                if (!said && now - t > 8000) break
                if (now - t > 20_000) break
            }
        } finally {
            capturing.set(false)
            capture.join(1000)
            rec.stop()
            rec.release()
        }
        // The pipe is closed: let AICore finish the last segment, then stop it.
        val waitUntil = SystemClock.elapsedRealtime() + 2500
        while (!done && error == null && SystemClock.elapsedRealtime() < waitUntil &&
            (partial.isNotEmpty() || finals.isEmpty() && heardAt > 0)) {
            kotlinx.coroutines.delay(50)
        }
        if (!done) {
            try { c.stopRecognition() } catch (e: Exception) { Log.w(TAG, "stopRecognition", e) }
            job.cancel()
        }
        try { source.close() } catch (_: Exception) {}
        if (live === me) live = null

        var text = (finals + partial).filter { it.isNotBlank() }.joinToString(" ")
        var engine = "aicore"
        val audio = synchronized(pcm) { pcm.toByteArray() }
        if (error != null) {
            Log.w(TAG, "AICore failed live, the phone's recognizer hears the same audio", error)
            engine = "android"
            text = try {
                withTimeout(30_000) { platform(audio, locale) }
            } catch (e: Exception) {
                Log.w(TAG, "the phone's recognizer failed too", e)
                engine = "none"
                ""
            }
        }
        return mapOf(
            "text" to text,
            "engine" to engine,
            "ms" to (SystemClock.elapsedRealtime() - t),
            "audioMs" to audio.size / 32,
            "aicoreError" to error?.message,
        )
    }

    private class UnavailableException(message: String) : Exception(message)

    /** 16 kHz mono 16-bit WAV recorder. */
    private inner class Recorder(private val file: File) {
        private var record: AudioRecord? = null
        private var thread: Thread? = null
        @Volatile private var running = false
        private var started = 0L

        @SuppressLint("MissingPermission") // the app asks for RECORD_AUDIO before the lab records
        fun start() {
            file.parentFile?.mkdirs()
            val min = AudioRecord.getMinBufferSize(RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
            val r = AudioRecord(MediaRecorder.AudioSource.VOICE_RECOGNITION, RATE, AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT, maxOf(min, RATE))
            record = r
            running = true
            started = SystemClock.elapsedRealtime()
            r.startRecording()
            thread = Thread {
                FileOutputStream(file).use { out ->
                    out.write(ByteArray(WAV_HEADER))
                    val buf = ByteArray(3200)
                    while (running) {
                        val n = r.read(buf, 0, buf.size)
                        if (n > 0) out.write(buf, 0, n)
                    }
                }
            }.also { it.start() }
        }

        fun stop(): Long {
            running = false
            thread?.join(2000)
            record?.run { stop(); release() }
            record = null
            writeHeader(file)
            return SystemClock.elapsedRealtime() - started
        }
    }

    private fun writeHeader(file: File) {
        val dataLen = (file.length() - WAV_HEADER).toInt()
        val h = ByteBuffer.allocate(WAV_HEADER).order(ByteOrder.LITTLE_ENDIAN).apply {
            put("RIFF".toByteArray()); putInt(36 + dataLen); put("WAVE".toByteArray())
            put("fmt ".toByteArray()); putInt(16); putShort(1); putShort(1); putInt(RATE); putInt(RATE * 2); putShort(2); putShort(16)
            put("data".toByteArray()); putInt(dataLen)
        }
        RandomAccessFile(file, "rw").use { it.seek(0); it.write(h.array()) }
    }

    private fun statusName(s: Int) = when (s) {
        FeatureStatus.AVAILABLE -> "available"
        FeatureStatus.DOWNLOADABLE -> "downloadable"
        FeatureStatus.DOWNLOADING -> "downloading"
        FeatureStatus.UNAVAILABLE -> "unavailable"
        else -> "unknown($s)"
    }

    companion object {
        private const val TAG = "FileeSpeech"
        private const val RATE = 16000
        private const val WAV_HEADER = 44
    }
}
